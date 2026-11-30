// wallpicker.c - Fast, Dark-Mode Wallpaper Picker in C + raylib for Hyprland & awww
#define _GNU_SOURCE
#include <raylib.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
#include <strings.h>
#include <math.h>
#include <unistd.h>
#include <dirent.h>
#include <fcntl.h>
#include <signal.h>
#include <pthread.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <limits.h>
#include <ctype.h>

#define STB_IMAGE_STATIC
#define STB_IMAGE_IMPLEMENTATION
#define STBI_NO_PSD
#define STBI_NO_TGA
#define STBI_NO_HDR
#define STBI_NO_PIC
#include <stb/stb_image.h>

#define THUMB_W 320
#define THUMB_H 180
#define MAX_WALLS 1024
#define PID_FILE "/tmp/wallpicker.pid"

typedef struct {
    char path[PATH_MAX];
    char name[256];
    char cache_path[PATH_MAX];
    Image thumb_img;
    Texture2D tex;
    volatile int state; // 0 = queued, 1 = img ready in RAM, 2 = texture ready on GPU, -1 = failed
} WallpaperItem;

typedef struct {
    Color bg;
    Color panel;
    Color card;
    Color card_hover;
    Color card_selected;
    Color text;
    Color text_dim;
    Color border;
    Color accent;
    Color active_badge;
} Palette;

static WallpaperItem g_items[MAX_WALLS];
static int g_item_count = 0;
static int g_filtered[MAX_WALLS];
static int g_filtered_count = 0;

static pthread_t g_loader_thread;
static pthread_mutex_t g_mutex = PTHREAD_MUTEX_INITIALIZER;
static volatile bool g_stop_loader = false;

static char g_home[512];
static char g_wall_dir[1024];
static char g_cache_dir[1024];
static char g_active_wall[PATH_MAX];
static char g_status_msg[512] = "Enter/Click: Apply  |  Shift+Enter: Apply & Close  |  /: Search  |  R: Random  |  Esc/Q: Quit";
static double g_status_time = 0.0;

// ============================================================================
// UTILITY & SYSTEM HELPERS
// ============================================================================

static void mkdir_p(const char *dir) {
    char tmp[PATH_MAX];
    snprintf(tmp, sizeof(tmp), "%s", dir);
    size_t len = strlen(tmp);
    if (len == 0) return;
    if (tmp[len - 1] == '/') tmp[len - 1] = '\0';
    for (char *p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            mkdir(tmp, 0755);
            *p = '/';
        }
    }
    mkdir(tmp, 0755);
}

static uint64_t fnv1a_hash(const void *data, size_t len, uint64_t h) {
    const uint8_t *bytes = (const uint8_t *)data;
    for (size_t i = 0; i < len; i++) {
        h ^= bytes[i];
        h *= 1099511628211ULL;
    }
    return h;
}

static bool has_image_ext(const char *name) {
    const char *dot = strrchr(name, '.');
    if (!dot) return false;
    return (strcasecmp(dot, ".png") == 0 ||
            strcasecmp(dot, ".jpg") == 0 ||
            strcasecmp(dot, ".jpeg") == 0 ||
            strcasecmp(dot, ".bmp") == 0 ||
            strcasecmp(dot, ".qoi") == 0);
}

static bool str_contains_ci(const char *haystack, const char *needle) {
    if (!needle[0]) return true;
    size_t nlen = strlen(needle);
    for (const char *p = haystack; *p; p++) {
        if (strncasecmp(p, needle, nlen) == 0) return true;
    }
    return false;
}

static void query_current_wallpaper(char out[PATH_MAX]) {
    out[0] = '\0';
    FILE *fp = popen("awww query 2>/dev/null", "r");
    if (!fp) return;
    char line[PATH_MAX + 256];
    while (fgets(line, sizeof(line), fp)) {
        char *p = strstr(line, "image: ");
        if (p) {
            p += 7;
            while (*p == ' ') p++;
            char *nl = strpbrk(p, "\r\n");
            if (nl) *nl = '\0';
            if (!realpath(p, out)) {
                snprintf(out, PATH_MAX, "%s", p);
            }
            break;
        }
    }
    pclose(fp);
}

static void apply_wallpaper_async(const char *path, const char *name) {
    snprintf(g_active_wall, sizeof(g_active_wall), "%s", path);
    snprintf(g_status_msg, sizeof(g_status_msg), "Applied wallpaper: %s", name);
    g_status_time = GetTime();

    pid_t pid = fork();
    if (pid == 0) {
        setsid();
        int devnull = open("/dev/null", O_RDWR);
        if (devnull >= 0) {
            dup2(devnull, STDOUT_FILENO);
            dup2(devnull, STDERR_FILENO);
            close(devnull);
        }

        // Ensure awww-daemon is running
        if (system("pgrep -x awww-daemon >/dev/null 2>&1") != 0) {
            if (fork() == 0) {
                execlp("awww-daemon", "awww-daemon", (char *)NULL);
                _exit(127);
            }
            usleep(250000);
        }

        // Run awww img with smooth transition
        pid_t wp_pid = fork();
        if (wp_pid == 0) {
            execlp("awww", "awww", "img", path,
                   "--transition-type", "grow",
                   "--transition-pos", "0.5,0.5",
                   "--transition-fps", "60",
                   "--transition-duration", "1.2",
                   (char *)NULL);
            _exit(127);
        }
        if (wp_pid > 0) {
            waitpid(wp_pid, NULL, 0);
        }

        // Trigger dtheme update if present
        char update_bin[PATH_MAX];
        snprintf(update_bin, sizeof(update_bin), "%s/.local/bin/dtheme", g_home);
        if (access(update_bin, X_OK) == 0) {
            execl(update_bin, update_bin, "apply", path, (char *)NULL);
        }
        _exit(0);
    }
}

static Color parse_hex_color(const char *hex, Color fallback) {
    if (!hex) return fallback;
    while (*hex == ' ' || *hex == '#') hex++;
    if (strlen(hex) < 6) return fallback;
    unsigned int r = 0, g = 0, b = 0;
    if (sscanf(hex, "%02x%02x%02x", &r, &g, &b) == 3) {
        return (Color){ (unsigned char)r, (unsigned char)g, (unsigned char)b, 255 };
    }
    return fallback;
}

static void load_accent_from_waybar(Color *accent, Color *badge) {
    char css_path[PATH_MAX];
    snprintf(css_path, sizeof(css_path), "%s/.config/waybar/colors.css", g_home);
    FILE *fp = fopen(css_path, "r");
    if (!fp) return;
    char line[256];
    while (fgets(line, sizeof(line), fp)) {
        char *p3 = strstr(line, "@define-color color3 ");
        if (p3) {
            *accent = parse_hex_color(p3 + 21, *accent);
        }
        char *p4 = strstr(line, "@define-color color4 ");
        if (p4) {
            *badge = parse_hex_color(p4 + 21, *badge);
        }
    }
    fclose(fp);
}

static Palette get_palette(bool dark_mode) {
    Color accent = { 217, 109, 48, 255 };      // #D96D30
    Color badge  = { 140, 133, 230, 255 };     // #8C85E6

    if (dark_mode) {
        return (Palette){
            .bg            = { 16, 17, 20, 255 },   // #101114
            .panel         = { 22, 24, 29, 255 },   // #16181D
            .card          = { 28, 31, 38, 255 },   // #1C1F26
            .card_hover    = { 38, 42, 52, 255 },   // #262A34
            .card_selected = { 46, 50, 62, 255 },   // #2E323E
            .text          = { 244, 236, 228, 255 },// #F4ECE4
            .text_dim      = { 150, 146, 142, 255 },// #96928E
            .border        = { 48, 52, 64, 255 },   // #303440
            .accent        = accent,
            .active_badge  = badge,
        };
    } else {
        return (Palette){
            .bg            = { 244, 240, 236, 255 },
            .panel         = { 234, 228, 222, 255 },
            .card          = { 252, 249, 246, 255 },
            .card_hover    = { 228, 220, 212, 255 },
            .card_selected = { 220, 210, 200, 255 },
            .text          = { 28, 26, 25, 255 },
            .text_dim      = { 110, 104, 98, 255 },
            .border        = { 205, 196, 188, 255 },
            .accent        = accent,
            .active_badge  = badge,
        };
    }
}

// ============================================================================
// BACKGROUND THUMBNAIL LOADER
// ============================================================================

static Image create_thumbnail_from_rgba(const unsigned char *src, int w, int h) {
    unsigned char *dst = (unsigned char *)MemAlloc(THUMB_W * THUMB_H * 4);
    if (!dst) return (Image){ 0 };

    double target_aspect = (double)THUMB_W / (double)THUMB_H;
    double src_aspect = (double)w / (double)h;
    double crop_x = 0.0, crop_y = 0.0, crop_w = (double)w, crop_h = (double)h;

    if (src_aspect > target_aspect) {
        crop_w = crop_h * target_aspect;
        crop_x = ((double)w - crop_w) * 0.5;
    } else if (src_aspect < target_aspect) {
        crop_h = crop_w / target_aspect;
        crop_y = ((double)h - crop_h) * 0.5;
    }

    for (int ty = 0; ty < THUMB_H; ty++) {
        double sy = crop_y + ((ty + 0.5) * crop_h) / (double)THUMB_H - 0.5;
        int y0 = (int)floor(sy);
        int y1 = y0 + 1;
        double fy = sy - y0;
        if (y0 < 0) y0 = 0;
        if (y1 >= h) y1 = h - 1;
        if (y0 >= h) y0 = h - 1;

        for (int tx = 0; tx < THUMB_W; tx++) {
            double sx = crop_x + ((tx + 0.5) * crop_w) / (double)THUMB_W - 0.5;
            int x0 = (int)floor(sx);
            int x1 = x0 + 1;
            double fx = sx - x0;
            if (x0 < 0) x0 = 0;
            if (x1 >= w) x1 = w - 1;
            if (x0 >= w) x0 = w - 1;

            const unsigned char *p00 = src + ((size_t)y0 * w + x0) * 4;
            const unsigned char *p10 = src + ((size_t)y0 * w + x1) * 4;
            const unsigned char *p01 = src + ((size_t)y1 * w + x0) * 4;
            const unsigned char *p11 = src + ((size_t)y1 * w + x1) * 4;

            unsigned char *out = dst + (ty * THUMB_W + tx) * 4;
            for (int c = 0; c < 3; c++) {
                double top = p00[c] * (1.0 - fx) + p10[c] * fx;
                double bot = p01[c] * (1.0 - fx) + p11[c] * fx;
                int val = (int)(top * (1.0 - fy) + bot * fy + 0.5);
                out[c] = (unsigned char)(val < 0 ? 0 : (val > 255 ? 255 : val));
            }
            out[3] = 255;
        }
    }

    return (Image){
        .data = dst,
        .width = THUMB_W,
        .height = THUMB_H,
        .mipmaps = 1,
        .format = PIXELFORMAT_UNCOMPRESSED_R8G8B8A8
    };
}

static void *thumbnail_loader_main(void *arg) {
    (void)arg;
    for (int i = 0; i < g_item_count && !g_stop_loader; i++) {
        Image img = { 0 };
        if (access(g_items[i].cache_path, R_OK) == 0) {
            img = LoadImage(g_items[i].cache_path);
        }

        if (img.data == NULL || img.width <= 0 || img.height <= 0) {
            int w = 0, h = 0, comp = 0;
            unsigned char *pixels = stbi_load(g_items[i].path, &w, &h, &comp, 4);
            if (pixels != NULL && w > 0 && h > 0) {
                img = create_thumbnail_from_rgba(pixels, w, h);
                stbi_image_free(pixels);
                if (img.data != NULL) {
                    ExportImage(img, g_items[i].cache_path);
                }
            }
        }

        pthread_mutex_lock(&g_mutex);
        if (img.data != NULL && img.width > 0 && img.height > 0) {
            g_items[i].thumb_img = img;
            g_items[i].state = 1;
        } else {
            g_items[i].state = -1;
        }
        pthread_mutex_unlock(&g_mutex);
    }
    return NULL;
}

static int cmp_items(const void *a, const void *b) {
    const WallpaperItem *wa = (const WallpaperItem *)a;
    const WallpaperItem *wb = (const WallpaperItem *)b;
    return strcasecmp(wa->name, wb->name);
}

static void scan_wallpapers(const char *dir_path) {
    DIR *d = opendir(dir_path);
    if (!d) return;

    struct dirent *ent;
    while ((ent = readdir(d)) != NULL && g_item_count < MAX_WALLS) {
        if (ent->d_name[0] == '.') continue;
        if (!has_image_ext(ent->d_name)) continue;

        char full[PATH_MAX];
        snprintf(full, sizeof(full), "%s/%s", dir_path, ent->d_name);

        struct stat st;
        if (stat(full, &st) != 0 || !S_ISREG(st.st_mode)) continue;

        WallpaperItem *item = &g_items[g_item_count];
        memset(item, 0, sizeof(*item));
        if (!realpath(full, item->path)) {
            snprintf(item->path, sizeof(item->path), "%s", full);
        }
        snprintf(item->name, sizeof(item->name), "%s", ent->d_name);

        uint64_t h = 14695981039346656037ULL;
        h = fnv1a_hash(item->path, strlen(item->path), h);
        h = fnv1a_hash(&st.st_mtime, sizeof(st.st_mtime), h);
        h = fnv1a_hash(&st.st_size, sizeof(st.st_size), h);

        snprintf(item->cache_path, sizeof(item->cache_path),
                 "%s/%016llx.qoi", g_cache_dir, (unsigned long long)h);
        item->state = 0;
        g_item_count++;
    }
    closedir(d);

    qsort(g_items, g_item_count, sizeof(WallpaperItem), cmp_items);
}

static void rebuild_filter(const char *query, int *selected_idx) {
    int prev_real = (*selected_idx >= 0 && *selected_idx < g_filtered_count)
                        ? g_filtered[*selected_idx]
                        : -1;
    g_filtered_count = 0;
    int new_sel = 0;

    for (int i = 0; i < g_item_count; i++) {
        if (str_contains_ci(g_items[i].name, query)) {
            if (i == prev_real) new_sel = g_filtered_count;
            g_filtered[g_filtered_count++] = i;
        }
    }
    *selected_idx = (g_filtered_count > 0) ? new_sel : 0;
}

static void draw_truncated_text(Font font, const char *text, Vector2 pos, float font_size, float max_width, Color color) {
    Vector2 sz = MeasureTextEx(font, text, font_size, 0.5f);
    if (sz.x <= max_width) {
        DrawTextEx(font, text, pos, font_size, 0.5f, color);
        return;
    }
    char buf[256];
    snprintf(buf, sizeof(buf), "%s", text);
    size_t len = strlen(buf);
    while (len > 4) {
        buf[len - 1] = '\0';
        buf[len - 2] = '.';
        buf[len - 3] = '.';
        len--;
        if (MeasureTextEx(font, buf, font_size, 0.5f).x <= max_width) break;
    }
    DrawTextEx(font, buf, pos, font_size, 0.5f, color);
}

// ============================================================================
// SINGLE-INSTANCE / TOGGLE HANDLING
// ============================================================================

static bool handle_existing_instance(bool toggle_mode) {
    FILE *fp = fopen(PID_FILE, "r");
    if (fp) {
        int pid = 0;
        if (fscanf(fp, "%d", &pid) == 1 && pid > 0 && pid != getpid()) {
            if (kill(pid, 0) == 0) {
                if (toggle_mode) {
                    kill(pid, SIGTERM);
                }
                fclose(fp);
                return true;
            }
        }
        fclose(fp);
    }

    fp = fopen(PID_FILE, "w");
    if (fp) {
        fprintf(fp, "%d\n", getpid());
        fclose(fp);
    }
    return false;
}

static volatile sig_atomic_t g_should_quit = 0;
static void on_sigterm(int sig) {
    (void)sig;
    g_should_quit = 1;
}

// ============================================================================
// MAIN UI LOOP
// ============================================================================

int main(int argc, char **argv) {
    signal(SIGTERM, on_sigterm);
    signal(SIGINT, on_sigterm);
    signal(SIGCHLD, SIG_IGN);

    const char *home = getenv("HOME");
    snprintf(g_home, sizeof(g_home), "%s", (home && home[0]) ? home : "/home/oarabile");
    snprintf(g_wall_dir, sizeof(g_wall_dir), "%s/Pictures/Wallpapers", g_home);
    snprintf(g_cache_dir, sizeof(g_cache_dir), "%s/.cache/wallpicker", g_home);

    bool toggle_mode = true;
    bool dark_mode = true; // Dark mode by default as requested
    bool precache_only = false;

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--no-toggle") == 0) {
            toggle_mode = false;
        } else if (strcmp(argv[i], "--precache") == 0) {
            precache_only = true;
            toggle_mode = false;
        } else if (strcmp(argv[i], "--light") == 0) {
            dark_mode = false;
        } else if (strcmp(argv[i], "--dark") == 0) {
            dark_mode = true;
        } else if (argv[i][0] != '-') {
            snprintf(g_wall_dir, sizeof(g_wall_dir), "%s", argv[i]);
        }
    }

    if (!precache_only && handle_existing_instance(toggle_mode)) {
        return 0;
    }

    mkdir_p(g_cache_dir);
    query_current_wallpaper(g_active_wall);
    scan_wallpapers(g_wall_dir);

    if (precache_only) {
        SetTraceLogLevel(LOG_WARNING);
        thumbnail_loader_main(NULL);
        for (int i = 0; i < g_item_count; i++) {
            if (g_items[i].state == 1 && g_items[i].thumb_img.data != NULL) {
                UnloadImage(g_items[i].thumb_img);
            }
        }
        return 0;
    }

    int selected = 0;
    rebuild_filter("", &selected);

    for (int i = 0; i < g_filtered_count; i++) {
        if (strcmp(g_items[g_filtered[i]].path, g_active_wall) == 0) {
            selected = i;
            break;
        }
    }

    SetTraceLogLevel(LOG_WARNING);
    SetConfigFlags(FLAG_WINDOW_RESIZABLE | FLAG_MSAA_4X_HINT | FLAG_VSYNC_HINT);
    InitWindow(980, 640, "Wallpaper Picker");
    SetWindowMinSize(520, 380);
    SetTargetFPS(60);
    SetExitKey(KEY_NULL);

    Font ui_font = GetFontDefault();
    bool has_custom_font = false;
    const char *font_paths[] = {
        "/usr/share/fonts/TTF/JetBrainsMonoNerdFontPropo-SemiBold.ttf",
        "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-SemiBold.ttf",
        "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Regular.ttf",
        "/usr/share/fonts/TTF/Arial.TTF",
        NULL
    };
    for (int i = 0; font_paths[i]; i++) {
        if (access(font_paths[i], R_OK) == 0) {
            ui_font = LoadFontEx(font_paths[i], 32, NULL, 0);
            SetTextureFilter(ui_font.texture, TEXTURE_FILTER_BILINEAR);
            has_custom_font = true;
            break;
        }
    }

    pthread_create(&g_loader_thread, NULL, thumbnail_loader_main, NULL);

    Palette pal = get_palette(dark_mode);
    bool search_focused = false;
    char search_query[128] = {0};

    float scroll_y = 0.0f;
    float target_scroll_y = 0.0f;
    bool initial_scroll_done = false;

    while (!WindowShouldClose() && !g_should_quit) {
        int uploaded = 0;
        pthread_mutex_lock(&g_mutex);
        for (int i = 0; i < g_item_count && uploaded < 4; i++) {
            if (g_items[i].state == 1) {
                g_items[i].tex = LoadTextureFromImage(g_items[i].thumb_img);
                SetTextureFilter(g_items[i].tex, TEXTURE_FILTER_BILINEAR);
                UnloadImage(g_items[i].thumb_img);
                memset(&g_items[i].thumb_img, 0, sizeof(Image));
                g_items[i].state = 2;
                uploaded++;
            }
        }
        pthread_mutex_unlock(&g_mutex);

        int sw = GetScreenWidth();
        int sh = GetScreenHeight();
        int header_h = 54;
        int footer_h = 34;
        int grid_top = header_h;
        int grid_h = sh - header_h - footer_h;

        int pad = 16;
        int cols = (sw - pad) / (240 + pad);
        if (cols < 2) cols = 2;
        if (cols > 6) cols = 6;

        float card_w = (float)(sw - pad * (cols + 1)) / (float)cols;
        float img_h = card_w * ((float)THUMB_H / (float)THUMB_W);
        float label_h = 32.0f;
        float card_h = img_h + label_h;

        int total_rows = (g_filtered_count + cols - 1) / cols;
        float content_h = pad + total_rows * (card_h + pad);
        float max_scroll = content_h - (float)grid_h;
        if (max_scroll < 0.0f) max_scroll = 0.0f;

        if (!initial_scroll_done && g_filtered_count > 0) {
            int sel_row = selected / cols;
            float row_top = pad + sel_row * (card_h + pad);
            target_scroll_y = row_top - (grid_h - card_h) * 0.5f;
            if (target_scroll_y < 0.0f) target_scroll_y = 0.0f;
            if (target_scroll_y > max_scroll) target_scroll_y = max_scroll;
            scroll_y = target_scroll_y;
            initial_scroll_done = true;
        }

        // --- INPUT HANDLING ---
        bool nav_used = false;
        if (search_focused) {
            int ch;
            while ((ch = GetCharPressed()) > 0) {
                if (ch >= 32 && ch < 127 && strlen(search_query) + 1 < sizeof(search_query)) {
                    size_t len = strlen(search_query);
                    search_query[len] = (char)ch;
                    search_query[len + 1] = '\0';
                    rebuild_filter(search_query, &selected);
                    nav_used = true;
                }
            }
            if (IsKeyPressed(KEY_BACKSPACE) || IsKeyPressedRepeat(KEY_BACKSPACE)) {
                size_t len = strlen(search_query);
                if (len > 0) {
                    search_query[len - 1] = '\0';
                    rebuild_filter(search_query, &selected);
                    nav_used = true;
                }
            }
            if (IsKeyPressed(KEY_ESCAPE)) {
                if (search_query[0]) {
                    search_query[0] = '\0';
                    rebuild_filter(search_query, &selected);
                }
                search_focused = false;
            } else if (IsKeyPressed(KEY_ENTER) || IsKeyPressed(KEY_KP_ENTER)) {
                search_focused = false;
                if (g_filtered_count > 0) {
                    WallpaperItem *it = &g_items[g_filtered[selected]];
                    apply_wallpaper_async(it->path, it->name);
                    pal = get_palette(dark_mode);
                }
            } else if (IsKeyPressed(KEY_DOWN)) {
                search_focused = false;
            }
        } else {
            if (IsKeyPressed(KEY_ESCAPE) || IsKeyPressed(KEY_Q)) {
                break;
            }
            if (IsKeyPressed(KEY_SLASH) ||
                ((IsKeyDown(KEY_LEFT_CONTROL) || IsKeyDown(KEY_RIGHT_CONTROL)) && IsKeyPressed(KEY_F))) {
                search_focused = true;
            }
            if (IsKeyPressed(KEY_T) && (IsKeyDown(KEY_LEFT_CONTROL) || IsKeyDown(KEY_RIGHT_CONTROL))) {
                dark_mode = !dark_mode;
                pal = get_palette(dark_mode);
            }

            if (g_filtered_count > 0) {
                if (IsKeyPressed(KEY_RIGHT) || IsKeyPressedRepeat(KEY_RIGHT) ||
                    IsKeyPressed(KEY_L)     || IsKeyPressedRepeat(KEY_L)) {
                    if (selected + 1 < g_filtered_count) selected++;
                    nav_used = true;
                }
                if (IsKeyPressed(KEY_LEFT) || IsKeyPressedRepeat(KEY_LEFT) ||
                    IsKeyPressed(KEY_H)    || IsKeyPressedRepeat(KEY_H)) {
                    if (selected > 0) selected--;
                    nav_used = true;
                }
                if (IsKeyPressed(KEY_DOWN) || IsKeyPressedRepeat(KEY_DOWN) ||
                    IsKeyPressed(KEY_J)    || IsKeyPressedRepeat(KEY_J)) {
                    if (selected + cols < g_filtered_count) selected += cols;
                    else selected = g_filtered_count - 1;
                    nav_used = true;
                }
                if (IsKeyPressed(KEY_UP) || IsKeyPressedRepeat(KEY_UP) ||
                    IsKeyPressed(KEY_K)  || IsKeyPressedRepeat(KEY_K)) {
                    if (selected - cols >= 0) selected -= cols;
                    else selected = 0;
                    nav_used = true;
                }
                if (IsKeyPressed(KEY_HOME)) {
                    selected = 0;
                    nav_used = true;
                }
                if (IsKeyPressed(KEY_END)) {
                    selected = g_filtered_count - 1;
                    nav_used = true;
                }
                if (IsKeyPressed(KEY_PAGE_DOWN)) {
                    selected += cols * 3;
                    if (selected >= g_filtered_count) selected = g_filtered_count - 1;
                    nav_used = true;
                }
                if (IsKeyPressed(KEY_PAGE_UP)) {
                    selected -= cols * 3;
                    if (selected < 0) selected = 0;
                    nav_used = true;
                }
                if (IsKeyPressed(KEY_R)) {
                    selected = GetRandomValue(0, g_filtered_count - 1);
                    WallpaperItem *it = &g_items[g_filtered[selected]];
                    apply_wallpaper_async(it->path, it->name);
                    nav_used = true;
                }
                if (IsKeyPressed(KEY_ENTER) || IsKeyPressed(KEY_KP_ENTER) || IsKeyPressed(KEY_SPACE)) {
                    WallpaperItem *it = &g_items[g_filtered[selected]];
                    apply_wallpaper_async(it->path, it->name);
                    if (IsKeyDown(KEY_LEFT_SHIFT) || IsKeyDown(KEY_RIGHT_SHIFT)) {
                        break;
                    }
                }
            }
        }

        if (nav_used && g_filtered_count > 0) {
            int sel_row = selected / cols;
            float row_top = pad + sel_row * (card_h + pad);
            float row_bottom = row_top + card_h + pad;
            if (row_top < target_scroll_y) {
                target_scroll_y = row_top - pad;
            } else if (row_bottom > target_scroll_y + grid_h) {
                target_scroll_y = row_bottom - grid_h;
            }
        }

        float wheel = GetMouseWheelMove();
        if (fabsf(wheel) > 0.01f) {
            target_scroll_y -= wheel * 95.0f;
        }
        if (target_scroll_y < 0.0f) target_scroll_y = 0.0f;
        if (target_scroll_y > max_scroll) target_scroll_y = max_scroll;
        scroll_y += (target_scroll_y - scroll_y) * 0.25f;

        Vector2 mouse = GetMousePosition();
        bool mouse_in_grid = (mouse.y >= grid_top && mouse.y < sh - footer_h);

        Rectangle search_box = { (float)(sw - 290 - pad), 11.0f, 290.0f, 32.0f };
        if (IsMouseButtonPressed(MOUSE_BUTTON_LEFT)) {
            if (CheckCollisionPointRec(mouse, search_box)) {
                search_focused = true;
            } else if (mouse.y < grid_top) {
                search_focused = false;
            }
        }

        // --- DRAWING ---
        BeginDrawing();
        ClearBackground(pal.bg);

        BeginScissorMode(0, grid_top, sw, grid_h);
        for (int idx = 0; idx < g_filtered_count; idx++) {
            int r = idx / cols;
            int c = idx % cols;
            float cx = pad + c * (card_w + pad);
            float cy = grid_top + pad + r * (card_h + pad) - scroll_y;

            if (cy + card_h < grid_top || cy > sh - footer_h) continue;

            WallpaperItem *it = &g_items[g_filtered[idx]];
            Rectangle card_rec = { cx, cy, card_w, card_h };
            Rectangle img_rec  = { cx + 3, cy + 3, card_w - 6, img_h - 3 };

            bool hovered = mouse_in_grid && CheckCollisionPointRec(mouse, card_rec);
            bool is_sel = (idx == selected);
            bool is_active = (g_active_wall[0] && strcmp(it->path, g_active_wall) == 0);

            if (hovered && IsMouseButtonPressed(MOUSE_BUTTON_LEFT)) {
                selected = idx;
                is_sel = true;
                search_focused = false;
                apply_wallpaper_async(it->path, it->name);
            }

            Color card_col = is_sel ? pal.card_selected : (hovered ? pal.card_hover : pal.card);
            DrawRectangleRounded(card_rec, 0.05f, 6, card_col);

            if (it->state == 2 && it->tex.id > 0) {
                Rectangle src = { 0, 0, (float)it->tex.width, (float)it->tex.height };
                DrawTexturePro(it->tex, src, img_rec, (Vector2){0, 0}, 0.0f, WHITE);
            } else {
                DrawRectangleRec(img_rec, pal.panel);
                const char *st_txt = (it->state == -1) ? "Unavailable" : "Loading...";
                Vector2 tsz = MeasureTextEx(ui_font, st_txt, 14.0f, 0.5f);
                DrawTextEx(ui_font, st_txt,
                           (Vector2){ img_rec.x + (img_rec.width - tsz.x) * 0.5f,
                                      img_rec.y + (img_rec.height - tsz.y) * 0.5f },
                           14.0f, 0.5f, pal.text_dim);
            }

            if (is_active) {
                Rectangle badge_rec = { img_rec.x + img_rec.width - 66, img_rec.y + 8, 58, 20 };
                DrawRectangleRounded(badge_rec, 0.35f, 4, pal.active_badge);
                DrawTextEx(ui_font, "ACTIVE",
                           (Vector2){ badge_rec.x + 8, badge_rec.y + 3 },
                           13.0f, 0.5f, (Color){18, 19, 22, 255});
            }

            draw_truncated_text(
                ui_font,
                it->name,
                (Vector2){ cx + 10, cy + img_h + 7 },
                14.0f,
                card_w - 20.0f,
                is_sel ? pal.text : pal.text_dim
            );

            if (is_sel) {
                DrawRectangleRoundedLinesEx(card_rec, 0.05f, 6, 2.5f, pal.accent);
            } else if (is_active) {
                DrawRectangleRoundedLinesEx(card_rec, 0.05f, 6, 1.5f, pal.active_badge);
            } else if (hovered) {
                DrawRectangleRoundedLinesEx(card_rec, 0.05f, 6, 1.5f, pal.border);
            }
        }

        if (g_filtered_count == 0) {
            const char *empty_msg = "No matching wallpapers found";
            Vector2 msz = MeasureTextEx(ui_font, empty_msg, 18.0f, 0.5f);
            DrawTextEx(ui_font, empty_msg,
                       (Vector2){ (sw - msz.x) * 0.5f, grid_top + (grid_h - msz.y) * 0.5f },
                       18.0f, 0.5f, pal.text_dim);
        }

        if (max_scroll > 1.0f) {
            float bar_h = (float)grid_h * ((float)grid_h / content_h);
            if (bar_h < 30.0f) bar_h = 30.0f;
            float bar_y = grid_top + (scroll_y / max_scroll) * (grid_h - bar_h);
            DrawRectangleRounded((Rectangle){ (float)(sw - 6), bar_y, 4.0f, bar_h }, 0.5f, 4, pal.border);
        }
        EndScissorMode();

        // Top Header Bar
        DrawRectangle(0, 0, sw, header_h, pal.panel);
        DrawLine(0, header_h - 1, sw, header_h - 1, pal.border);

        char title_buf[128];
        snprintf(title_buf, sizeof(title_buf), "Wallpapers (%d/%d)", g_filtered_count, g_item_count);
        DrawTextEx(ui_font, title_buf, (Vector2){ (float)pad, 17.0f }, 19.0f, 0.5f, pal.text);

        // Search Box
        DrawRectangleRounded(search_box, 0.25f, 6, pal.card);
        DrawRectangleRoundedLinesEx(search_box, 0.25f, 6, 1.5f, search_focused ? pal.accent : pal.border);
        const char *s_disp = (search_query[0] || search_focused) ? search_query : "Search (/) ...";
        Color s_col = (search_query[0] || search_focused) ? pal.text : pal.text_dim;
        draw_truncated_text(ui_font, s_disp, (Vector2){ search_box.x + 10, search_box.y + 8 }, 15.0f, search_box.width - 20, s_col);

        // Bottom Status Bar
        DrawRectangle(0, sh - footer_h, sw, footer_h, pal.panel);
        DrawLine(0, sh - footer_h, sw, sh - footer_h, pal.border);
        Color status_col = (g_status_time > 0.0 && GetTime() - g_status_time < 3.0) ? pal.accent : pal.text_dim;
        draw_truncated_text(ui_font, g_status_msg, (Vector2){ (float)pad, (float)(sh - footer_h + 9) }, 14.0f, (float)(sw - pad * 2), status_col);

        EndDrawing();
    }

    g_stop_loader = true;
    pthread_join(g_loader_thread, NULL);

    for (int i = 0; i < g_item_count; i++) {
        if (g_items[i].state == 2 && g_items[i].tex.id > 0) {
            UnloadTexture(g_items[i].tex);
        } else if (g_items[i].state == 1 && g_items[i].thumb_img.data != NULL) {
            UnloadImage(g_items[i].thumb_img);
        }
    }
    if (has_custom_font) {
        UnloadFont(ui_font);
    }
    CloseWindow();
    unlink(PID_FILE);
    return 0;
}
