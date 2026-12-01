import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import "WidgetCatalog.js" as Catalog
import ".."

PanelWindow {
    id: root

    required property var modelData
    signal pickerRequested()
    signal wallpaperRequested()

    screen: modelData
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop"
    // Keep keyboardFocus None by default so clicking/dragging widgets never steals
    // Hyprland keyboard focus from newly launched apps. Switch to OnDemand only while
    // the context menu is open or a text-input widget (Scratchpad, Tasks, Countdown)
    // is actively being hovered/edited.
    WlrLayershell.keyboardFocus: (!root.suppressKeyboardFocus && (root.menuOpen || root.anyWidgetWantsKeyboard))
                                 ? WlrKeyboardFocus.OnDemand
                                 : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    property bool menuOpen: false
    property real lastContextX: 200
    property real lastContextY: 160
    property bool anyWidgetWantsKeyboard: false
    property bool suppressKeyboardFocus: false
    property int topZ: 10
    readonly property string screenName: root.screen ? String(root.screen.name || "") : ""

    // Pending folder placement coordinates (used by portal picker, drag-and-drop & clipboard paste)
    property real pendingDropX: 200
    property real pendingDropY: 160

    // ---- Per-Folder Wallpaper Readability Contrast (computed ONCE per wallpaper / move) ----
    property var folderContrast: ({})
    property string _lastFolderContrastSig: ""
    property bool _pendingFolderContrast: false

    function folderContrastEntry(fid) {
        const m = root.folderContrast;
        return (m && m[fid]) ? m[fid] : null;
    }

    function scheduleFolderContrast(force) {
        if (force) root._pendingFolderContrast = true;
        folderContrastDebounce.restart();
    }

    function sampleFolderContrast(force) {
        if (!Config.desktopWidgetsEnabled || root.width < 120 || root.height < 120) return;
        const regs = [];
        for (let j = 0; j < folderRepeater.count; j++) {
            const fc = folderRepeater.itemAt(j);
            if (!fc || !fc.visible) continue;
            // Sample the exact label band at the bottom of the 96x102 folder tile
            regs.push({
                id: String(fc.folderId),
                x: Math.max(0, Math.round(fc.x + 5)),
                y: Math.max(0, Math.round(fc.y + 66)),
                w: Math.max(20, Math.round(fc.width - 10)),
                h: 24
            });
        }
        if (regs.length === 0) return;

        const sigParts = [];
        for (let i = 0; i < regs.length; i++) {
            const r = regs[i];
            sigParts.push(r.id + ":" + Math.round(r.x / 8) + "," + Math.round(r.y / 8));
        }
        const sig = root.screenName + "|" + Theme.wallpaperRevision + "|" + sigParts.join(";");
        if (!force && sig === root._lastFolderContrastSig) return;

        if (folderContrastProc.running) {
            root._pendingFolderContrast = true;
            return;
        }
        root._lastFolderContrastSig = sig;
        root._pendingFolderContrast = false;

        const payload = {
            monitor: root.screenName,
            screenW: Math.round(root.width),
            screenH: Math.round(root.height),
            regions: regs
        };
        folderContrastProc.command = [
            "python3",
            Quickshell.shellPath("scripts/wallpaper_contrast.py"),
            "--spec", JSON.stringify(payload)
        ];
        folderContrastProc.running = true;
    }

    Process {
        id: folderContrastProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse(text);
                    if (res && res.ok && res.regions) {
                        root.folderContrast = res.regions;
                    }
                } catch (e) {}
                if (root._pendingFolderContrast) {
                    folderContrastDebounce.restart();
                }
            }
        }
    }

    Timer {
        id: folderContrastDebounce
        interval: 150
        repeat: false
        onTriggered: root.sampleFolderContrast(root._pendingFolderContrast)
    }

    Connections {
        target: Theme
        function onWallpaperRevisionChanged() { root.scheduleFolderContrast(true); }
        function onLastTextChanged() { root.scheduleFolderContrast(true); }
        function onModeChanged() { root.scheduleFolderContrast(true); }
    }

    onWidthChanged: scheduleFolderContrast(true)
    onHeightChanged: scheduleFolderContrast(true)
    Component.onCompleted: scheduleFolderContrast(true)

    // ---- Multi-Selection, Rubber-Band Marquee, Group Drag & Live Equal-Spacing ----
    property var selectedKeys: []          // ["w:<widgetId>", "f:<folderId>", ...]
    property var groupDragStarts: ({})
    property bool groupDragging: false
    property bool marqueeActive: false
    property real marqueeStartX: 0
    property real marqueeStartY: 0
    property real marqueeCurX: 0
    property real marqueeCurY: 0
    property var marqueeBaseKeys: []

    property bool spacingDragging: false
    property int activeSpacingPx: 16
    property string activeSpacingAxis: "h" // "h" | "v"
    property var spacingDragSnapshot: []
    property var selectionBounds: ({ x: 0, y: 0, w: 0, h: 0 })

    function isKeySelected(key) {
        return selectedKeys.indexOf(key) >= 0;
    }

    function allVisibleDesktopItems() {
        const out = [];
        for (let i = 0; i < widgetRepeater.count; i++) {
            const ldr = widgetRepeater.itemAt(i);
            if (ldr && ldr.active && ldr.item && ldr.item.visible) {
                out.push({ key: "w:" + ldr.modelData.id, kind: "w", id: String(ldr.modelData.id), item: ldr.item });
            }
        }
        for (let j = 0; j < folderRepeater.count; j++) {
            const fc = folderRepeater.itemAt(j);
            if (fc && fc.visible) {
                out.push({ key: "f:" + fc.folderId, kind: "f", id: String(fc.folderId), item: fc });
            }
        }
        return out;
    }

    function getSelectedEntries() {
        const all = allVisibleDesktopItems();
        const out = [];
        for (let i = 0; i < all.length; i++) {
            if (selectedKeys.indexOf(all[i].key) >= 0) out.push(all[i]);
        }
        return out;
    }

    function syncSelectionVisuals() {
        const all = allVisibleDesktopItems();
        let minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
        let count = 0;
        const selItems = [];
        for (let i = 0; i < all.length; i++) {
            const sel = selectedKeys.indexOf(all[i].key) >= 0;
            if (sel) {
                const it = all[i].item;
                minX = Math.min(minX, it.x);
                minY = Math.min(minY, it.y);
                maxX = Math.max(maxX, it.x + it.width);
                maxY = Math.max(maxY, it.y + it.height);
                count++;
                selItems.push(all[i]);
            }
        }
        if (count > 0) {
            root.selectionBounds = { x: minX, y: minY, w: maxX - minX, h: maxY - minY };
            if (count >= 2 && !root.spacingDragging) {
                const axis = detectSpacingAxis(selItems);
                root.activeSpacingAxis = axis;
                root.activeSpacingPx = computeAverageGap(selItems, axis);
            }
        } else {
            root.selectionBounds = { x: 0, y: 0, w: 0, h: 0 };
        }
    }

    function clearSelection() {
        if (selectedKeys.length === 0) return;
        selectedKeys = [];
        syncSelectionVisuals();
    }

    function toggleKeySelection(key) {
        const next = selectedKeys.slice();
        const idx = next.indexOf(key);
        if (idx >= 0) next.splice(idx, 1);
        else next.push(key);
        selectedKeys = next;
        syncSelectionVisuals();
    }

    function updateMarqueeSelection() {
        const rx = Math.min(marqueeStartX, marqueeCurX);
        const ry = Math.min(marqueeStartY, marqueeCurY);
        const rw = Math.abs(marqueeCurX - marqueeStartX);
        const rh = Math.abs(marqueeCurY - marqueeStartY);
        const all = allVisibleDesktopItems();
        const next = marqueeBaseKeys.slice();
        for (let i = 0; i < all.length; i++) {
            const it = all[i].item;
            const intersects = !(it.x + it.width < rx || it.x > rx + rw || it.y + it.height < ry || it.y > ry + rh);
            if (intersects && next.indexOf(all[i].key) < 0) {
                next.push(all[i].key);
            }
        }
        selectedKeys = next;
        syncSelectionVisuals();
    }

    function beginGroupDrag() {
        const sel = getSelectedEntries();
        const starts = ({});
        for (let i = 0; i < sel.length; i++) {
            starts[sel[i].key] = { x: sel[i].item.x, y: sel[i].item.y };
        }
        groupDragStarts = starts;
        groupDragging = true;
    }

    function moveGroupDrag(anchorKey, dx, dy) {
        if (!groupDragging || Object.keys(groupDragStarts).length === 0) {
            beginGroupDrag();
        }
        const sel = getSelectedEntries();
        for (let i = 0; i < sel.length; i++) {
            const e = sel[i];
            if (e.key === anchorKey) continue;
            const st = groupDragStarts[e.key];
            if (!st) continue;
            const c = (e.item && typeof e.item.clampPosition === "function")
                ? e.item.clampPosition(st.x + dx, st.y + dy, e.item.width, e.item.height)
                : { x: Math.round(st.x + dx), y: Math.round(st.y + dy) };
            e.item.x = c.x;
            e.item.y = c.y;
        }
        syncSelectionVisuals();
    }

    function commitEntries(entries) {
        const widgetPatches = [];
        const folderPatches = [];
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i];
            const it = e.item;
            if (!it) continue;
            const c = (typeof it.clampPosition === "function")
                ? it.clampPosition(it.x, it.y, it.width, it.height)
                : { x: Math.round(it.x), y: Math.round(it.y) };
            it.x = c.x;
            it.y = c.y;
            if (e.kind === "w") {
                widgetPatches.push({
                    id: e.id,
                    patch: { x: c.x, y: c.y, width: it.width, height: it.height, expanded: !!it.expanded }
                });
            } else {
                folderPatches.push({
                    id: e.id,
                    patch: { x: c.x, y: c.y, width: it.width, height: it.height, expanded: false }
                });
            }
        }
        Config.batchUpdateDesktopItems(root.screenName, widgetPatches, folderPatches);
        Qt.callLater(root.syncSelectionVisuals);
        if (folderPatches.length > 0) root.scheduleFolderContrast(false);
    }

    function finishGroupDrag() {
        const sel = getSelectedEntries();
        groupDragging = false;
        commitEntries(sel);
        groupDragStarts = ({});
    }

    function detectSpacingAxis(entries) {
        if (entries.length < 2) return "h";
        let minCx = 1e9, maxCx = -1e9, minCy = 1e9, maxCy = -1e9;
        for (let i = 0; i < entries.length; i++) {
            const it = entries[i].item;
            const cx = it.x + it.width / 2;
            const cy = it.y + it.height / 2;
            minCx = Math.min(minCx, cx); maxCx = Math.max(maxCx, cx);
            minCy = Math.min(minCy, cy); maxCy = Math.max(maxCy, cy);
        }
        return (maxCx - minCx) >= (maxCy - minCy) ? "h" : "v";
    }

    function computeAverageGap(entries, axis) {
        if (entries.length < 2) return 16;
        const sorted = entries.slice().sort((a, b) => axis === "h" ? (a.item.x - b.item.x) : (a.item.y - b.item.y));
        let sum = 0;
        for (let i = 1; i < sorted.length; i++) {
            const prev = sorted[i - 1].item;
            const cur = sorted[i].item;
            sum += axis === "h" ? (cur.x - (prev.x + prev.width)) : (cur.y - (prev.y + prev.height));
        }
        return Math.max(0, Math.round(sum / (sorted.length - 1)));
    }

    // One-click equal spacing across horizontal ("h") or vertical ("v") axis.
    function distributeEqually(axis) {
        const sel = getSelectedEntries();
        if (sel.length < 2) return;
        root.activeSpacingAxis = axis;
        const sorted = sel.slice().sort((a, b) => axis === "h" ? (a.item.x - b.item.x) : (a.item.y - b.item.y));
        let gap = 16;
        if (sorted.length >= 3) {
            const first = sorted[0].item;
            const last = sorted[sorted.length - 1].item;
            const totalSpan = axis === "h"
                ? ((last.x + last.width) - first.x)
                : ((last.y + last.height) - first.y);
            let sumSize = 0;
            for (let i = 0; i < sorted.length; i++) {
                sumSize += axis === "h" ? sorted[i].item.width : sorted[i].item.height;
            }
            gap = Math.max(4, Math.round((totalSpan - sumSize) / (sorted.length - 1)));
        }
        let cursor = axis === "h" ? sorted[0].item.x : sorted[0].item.y;
        const crossAnchor = axis === "h" ? sorted[0].item.y : sorted[0].item.x;
        for (let i = 0; i < sorted.length; i++) {
            const it = sorted[i].item;
            const tx = axis === "h" ? cursor : crossAnchor;
            const ty = axis === "h" ? crossAnchor : cursor;
            const c = it.clampPosition(tx, ty, it.width, it.height);
            it.x = c.x;
            it.y = c.y;
            cursor += (axis === "h" ? it.width : it.height) + gap;
        }
        root.activeSpacingPx = gap;
        commitEntries(sorted);
        Notify.status("Spaced " + sorted.length + " items equally (" + gap + "px)");
    }

    // Interactive live equal-spacing scrubber (drag to set exact equal spacing in real time).
    function beginLiveSpacing(axis) {
        const sel = getSelectedEntries();
        if (sel.length < 2) return;
        root.activeSpacingAxis = axis || detectSpacingAxis(sel);
        const sorted = sel.slice().sort((a, b) => root.activeSpacingAxis === "h" ? (a.item.x - b.item.x) : (a.item.y - b.item.y));
        root.spacingDragSnapshot = sorted;
        root.activeSpacingPx = computeAverageGap(sorted, root.activeSpacingAxis);
        root.spacingDragging = true;
    }

    function updateLiveSpacing(gapPx) {
        if (!root.spacingDragging || root.spacingDragSnapshot.length < 2) return;
        const gap = Math.max(0, Math.min(140, Math.round(gapPx)));
        root.activeSpacingPx = gap;
        const axis = root.activeSpacingAxis;
        const sorted = root.spacingDragSnapshot;
        let cursor = axis === "h" ? sorted[0].item.x : sorted[0].item.y;
        for (let i = 0; i < sorted.length; i++) {
            const it = sorted[i].item;
            const tx = axis === "h" ? cursor : it.x;
            const ty = axis === "h" ? it.y : cursor;
            const c = it.clampPosition(tx, ty, it.width, it.height);
            it.x = c.x;
            it.y = c.y;
            cursor += (axis === "h" ? it.width : it.height) + gap;
        }
        syncSelectionVisuals();
    }

    function endLiveSpacing() {
        if (!root.spacingDragging) return;
        root.spacingDragging = false;
        commitEntries(root.spacingDragSnapshot);
        root.spacingDragSnapshot = [];
    }

    function alignSelection(mode) {
        const sel = getSelectedEntries();
        if (sel.length < 2) return;
        if (mode === "top") {
            let minY = 1e9;
            for (let i = 0; i < sel.length; i++) minY = Math.min(minY, sel[i].item.y);
            for (let i = 0; i < sel.length; i++) sel[i].item.y = Math.round(minY);
        } else if (mode === "left") {
            let minX = 1e9;
            for (let i = 0; i < sel.length; i++) minX = Math.min(minX, sel[i].item.x);
            for (let i = 0; i < sel.length; i++) sel[i].item.x = Math.round(minX);
        } else if (mode === "grid") {
            const sorted = sel.slice().sort((a, b) => (a.item.y - b.item.y) || (a.item.x - b.item.x));
            let originX = 1e9, originY = 1e9, cellW = 0, cellH = 0;
            for (let i = 0; i < sorted.length; i++) {
                originX = Math.min(originX, sorted[i].item.x);
                originY = Math.min(originY, sorted[i].item.y);
                cellW = Math.max(cellW, sorted[i].item.width);
                cellH = Math.max(cellH, sorted[i].item.height);
            }
            const gap = Math.max(12, root.activeSpacingPx || 16);
            const cols = Math.max(2, Math.ceil(Math.sqrt(sorted.length)));
            for (let i = 0; i < sorted.length; i++) {
                const col = i % cols;
                const row = Math.floor(i / cols);
                const it = sorted[i].item;
                const c = it.clampPosition(originX + col * (cellW + gap), originY + row * (cellH + gap), it.width, it.height);
                it.x = c.x;
                it.y = c.y;
            }
        }
        commitEntries(sel);
    }

    function pinFoldersAt(paths, baseX, baseY) {
        if (!Array.isArray(paths) || paths.length === 0) return;
        if (!Config.desktopWidgetsEnabled) Config.set("desktopWidgetsEnabled", true);
        let added = 0;
        for (let i = 0; i < paths.length; i++) {
            const p = String(paths[i] || "").trim();
            if (!p) continue;
            const tx = Math.max(Theme.popupGapLeft, Math.min(root.width - 108, baseX + i * 108));
            const ty = Math.max(Config.barHeight + Config.barMargin + Theme.popupGapTop, Math.min(root.height - 114, baseY));
            Config.addDesktopFolder(p, "", "", "", tx, ty);
            added++;
        }
        if (added === 1) {
            const parts = String(paths[0]).split("/").filter(s => s.length > 0);
            Notify.status("Pinned folder: " + (parts.length > 0 ? parts[parts.length - 1] : paths[0]));
        } else if (added > 1) {
            Notify.status("Pinned " + added + " folders to desktop");
        }
    }

    function openFolderPortal(xPos, yPos) {
        if (folderPortalProc.running) return;
        root.pendingDropX = xPos;
        root.pendingDropY = yPos;
        folderPortalProc.command = ["python3", Quickshell.shellPath("scripts/pick_folder.py")];
        folderPortalProc.running = true;
    }

    function pasteFolderFromClipboard(xPos, yPos) {
        if (clipFolderProc.running) return;
        root.pendingDropX = xPos;
        root.pendingDropY = yPos;
        clipFolderProc.command = ["python3", Quickshell.shellPath("scripts/clipboard_folders.py")];
        clipFolderProc.running = true;
    }

    function parseDroppedFolders(urls, rawText, xPos, yPos) {
        const args = ["python3", Quickshell.shellPath("scripts/clipboard_folders.py"), "--parse"];
        if (urls && urls.length > 0) {
            for (let i = 0; i < urls.length; i++) args.push(String(urls[i]));
        }
        if (rawText && String(rawText).trim().length > 0) {
            args.push(String(rawText));
        }
        if (args.length <= 3) return;
        root.pendingDropX = xPos;
        root.pendingDropY = yPos;
        dropParseProc.command = args;
        dropParseProc.running = true;
    }

    Process {
        id: folderPortalProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (Array.isArray(obj.paths) && obj.paths.length > 0) {
                        root.pinFoldersAt(obj.paths, root.pendingDropX, root.pendingDropY);
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: clipFolderProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (Array.isArray(obj.paths) && obj.paths.length > 0) {
                        root.pinFoldersAt(obj.paths, root.pendingDropX, root.pendingDropY);
                    } else {
                        Notify.status("No folder in clipboard to paste");
                    }
                } catch (e) {
                    Notify.status("No folder in clipboard to paste");
                }
            }
        }
    }

    Process {
        id: dropParseProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (Array.isArray(obj.paths) && obj.paths.length > 0) {
                        root.pinFoldersAt(obj.paths, root.pendingDropX, root.pendingDropY);
                    } else {
                        Notify.status("Drop a folder to pin it as a desktop reference");
                    }
                } catch (e) {}
            }
        }
    }

    // Magnetic snap guide overlay state (visible only while actively dragging a widget or folder)
    property real snapGuideX: -1
    property real snapGuideY: -1
    property string snapBadgeText: ""
    property real snapBadgeX: 0
    property real snapBadgeY: 0

    function clearSnapGuides() {
        root.snapGuideX = -1;
        root.snapGuideY = -1;
        root.snapBadgeText = "";
    }

    function collectSiblingRects(excludeItem) {
        const rects = [];
        for (let i = 0; i < widgetRepeater.count; i++) {
            const ldr = widgetRepeater.itemAt(i);
            if (ldr && ldr.item && ldr.item !== excludeItem && ldr.active && ldr.item.visible) {
                if (excludeItem && excludeItem.selected && ldr.item.selected) continue;
                rects.push({ x: ldr.item.x, y: ldr.item.y, w: ldr.item.width, h: ldr.item.height });
            }
        }
        for (let j = 0; j < folderRepeater.count; j++) {
            const fc = folderRepeater.itemAt(j);
            if (fc && fc !== excludeItem && fc.visible) {
                if (excludeItem && excludeItem.selected && fc.selected) continue;
                rects.push({ x: fc.x, y: fc.y, w: fc.width, h: fc.height });
            }
        }
        return rects;
    }

    function computeSnap(activeItem, rx, ry, w, h) {
        const snapDist = 9;
        const gap = Math.max(8, Theme.popupGapLeft);
        const margin = Math.max(8, Theme.popupGapLeft);
        const topSafe = Config.barHeight + Config.barMargin + Theme.popupGapTop;
        const siblings = collectSiblingRects(activeItem);

        let bestX = rx;
        let bestDx = snapDist + 1;
        let guideX = -1;

        let bestY = ry;
        let bestDy = snapDist + 1;
        let guideY = -1;

        function tryX(candidateX, lineX) {
            const d = Math.abs(rx - candidateX);
            if (d < bestDx) { bestDx = d; bestX = candidateX; guideX = lineX; }
        }
        function tryY(candidateY, lineY) {
            const d = Math.abs(ry - candidateY);
            if (d < bestDy) { bestDy = d; bestY = candidateY; guideY = lineY; }
        }

        // Screen edges & center
        tryX(margin, margin);
        tryX(root.width - margin - w, root.width - margin);
        tryX((root.width - w) / 2, root.width / 2);

        tryY(topSafe, topSafe);
        tryY(root.height - margin - h, root.height - margin);
        tryY((root.height - h) / 2, root.height / 2);

        // Sibling edges, centers & 12px tidy gap
        for (let i = 0; i < siblings.length; i++) {
            const s = siblings[i];
            tryX(s.x, s.x);
            tryX(s.x + s.w - w, s.x + s.w);
            tryX(s.x + s.w + gap, s.x + s.w + gap);
            tryX(s.x - gap - w, s.x - gap);
            tryX(s.x + s.w / 2 - w / 2, s.x + s.w / 2);

            tryY(s.y, s.y);
            tryY(s.y + s.h - h, s.y + s.h);
            tryY(s.y + s.h + gap, s.y + s.h + gap);
            tryY(s.y - gap - h, s.y - gap);
            tryY(s.y + s.h / 2 - h / 2, s.y + s.h / 2);
        }

        // Soft 16px grid fallback when not snapped to a sibling or edge
        if (guideX < 0) bestX = Math.round(rx / 16) * 16;
        if (guideY < 0) bestY = Math.round(ry / 16) * 16;

        root.snapGuideX = guideX;
        root.snapGuideY = guideY;
        root.snapBadgeX = Math.max(12, Math.min(root.width - 120, bestX));
        root.snapBadgeY = Math.max(topSafe, bestY - 26);
        root.snapBadgeText = Math.round(bestX) + ", " + Math.round(bestY);

        return { x: Math.round(bestX), y: Math.round(bestY) };
    }

    function refreshWidgetKeyboardFocus() {
        let wants = false;
        for (let i = 0; i < widgetRepeater.count; i++) {
            const loader = widgetRepeater.itemAt(i);
            if (loader && loader.item && loader.item.wantsKeyboardFocus) {
                wants = true;
                break;
            }
        }
        if (!wants) {
            for (let j = 0; j < folderRepeater.count; j++) {
                const fc = folderRepeater.itemAt(j);
                if (fc && fc.wantsKeyboardFocus) {
                    wants = true;
                    break;
                }
            }
        }
        root.anyWidgetWantsKeyboard = wants;
    }

    function releaseDesktopFocus() {
        root.menuOpen = false;
        for (let i = 0; i < widgetRepeater.count; i++) {
            const loader = widgetRepeater.itemAt(i);
            if (loader && loader.item && loader.item.releaseFocus) {
                loader.item.releaseFocus();
            }
        }
        for (let j = 0; j < folderRepeater.count; j++) {
            const fc = folderRepeater.itemAt(j);
            if (fc && fc.releaseFocus) fc.releaseFocus();
        }
        root.anyWidgetWantsKeyboard = false;
        root.suppressKeyboardFocus = true;
        focusReleaseCooldown.restart();
    }

    Timer {
        id: focusReleaseCooldown
        interval: 300
        repeat: false
        onTriggered: {
            root.suppressKeyboardFocus = false;
            root.refreshWidgetKeyboardFocus();
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? String(event.name || "") : "";
            if (name === "openwindow" || name === "activewindow" || name === "activewindowv2" || name === "workspace") {
                if (root.menuOpen || root.anyWidgetWantsKeyboard) {
                    root.releaseDesktopFocus();
                }
            }
        }
    }

    function bringToFront(item) {
        if (!item) return;
        root.topZ += 1;
        item.z = root.topZ;
    }

    function applyWidgetConfig(item, cfg) {
        if (!item || !cfg || item.dragging || item.resizing || root.groupDragging) return;
        const rawX = Math.round(Number(cfg.x) || 0);
        const rawY = Math.round(Number(cfg.y) || 0);
        const effMaxW = item.generalExpandedWidth ? Math.max(item.maxWidth, item.generalExpandedWidth) : item.maxWidth;
        const effMaxH = item.generalExpandedHeight ? Math.max(item.maxHeight, item.generalExpandedHeight) : item.maxHeight;
        const targetW = Math.max(item.minWidth, Math.min(effMaxW, Number(cfg.width) || item.width));
        const targetH = Math.max(item.minHeight, Math.min(effMaxH, Number(cfg.height) || item.height));
        item.width = targetW;
        item.height = targetH;
        item.expanded = !!cfg.expanded;
        if (root.width >= 200 && root.height >= 200) {
            item.boundsWidth = root.width;
            item.boundsHeight = root.height;
            const clamped = item.clampPosition(rawX, rawY, targetW, targetH);
            item.x = clamped.x;
            item.y = clamped.y;
        } else {
            item.x = rawX;
            item.y = rawY;
        }
    }

    // Drag-and-drop folders from Nautilus / file managers onto the desktop as references (never moves files).
    DropArea {
        id: desktopDropArea
        anchors.fill: parent
        z: 9980
        property bool activeDrag: false
        property real dragX: 0
        property real dragY: 0

        onEntered: (drag) => {
            if (drag.hasUrls || drag.hasText) {
                drag.accepted = true;
                drag.action = Qt.CopyAction;
                activeDrag = true;
                dragX = drag.x;
                dragY = drag.y;
            } else {
                drag.accepted = false;
            }
        }

        onPositionChanged: (drag) => {
            dragX = drag.x;
            dragY = drag.y;
        }

        onExited: activeDrag = false

        onDropped: (drop) => {
            activeDrag = false;
            drop.action = Qt.CopyAction;
            drop.accepted = true;
            root.parseDroppedFolders(drop.urls, drop.text, Math.round(drop.x - 48), Math.round(drop.y - 51));
        }
    }

    // Subtle visual drop indicator while dragging a folder over the desktop
    Rectangle {
        visible: desktopDropArea.activeDrag
        z: 9985
        x: Math.max(16, Math.min(root.width - width - 16, desktopDropArea.dragX - width / 2))
        y: Math.max(Config.barHeight + Config.barMargin + 16, Math.min(root.height - height - 16, desktopDropArea.dragY - 46))
        width: dropHintRow.implicitWidth + 24
        height: 34
        radius: Theme.popupRadius
        color: Theme.alpha(Theme.surface, 0.94)
        border.width: 1
        border.color: Theme.primary

        Row {
            id: dropHintRow
            anchors.centerIn: parent
            spacing: 8
            Text { text: "󰉋"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 14 }
            Text { text: "Drop to pin folder reference"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
        }
    }

    // Desktop background interaction:
    // - Left-click + drag draws a rubber-band marquee to multi-select widgets & folders
    // - Left-click without drag clears current selection
    // - Right-click opens the desktop context menu
    MouseArea {
        id: desktopBgMouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        z: 0
        property bool dragged: false

        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.lastContextX = mouse.x;
                root.lastContextY = mouse.y;
                const menu = contextMenu;
                menu.x = Math.max(12, Math.min(mouse.x, root.width - menu.width - 12));
                menu.y = Math.max(12, Math.min(mouse.y, root.height - menu.height - 12));
                root.menuOpen = true;
                return;
            }
            root.menuOpen = false;
            dragged = false;
            root.marqueeStartX = mouse.x;
            root.marqueeStartY = mouse.y;
            root.marqueeCurX = mouse.x;
            root.marqueeCurY = mouse.y;
            const additive = !!(mouse.modifiers & (Qt.ShiftModifier | Qt.ControlModifier));
            root.marqueeBaseKeys = additive ? root.selectedKeys.slice() : [];
        }

        onPositionChanged: (mouse) => {
            if (!(mouse.buttons & Qt.LeftButton)) return;
            root.marqueeCurX = mouse.x;
            root.marqueeCurY = mouse.y;
            if (!dragged && (Math.abs(mouse.x - root.marqueeStartX) > 6 || Math.abs(mouse.y - root.marqueeStartY) > 6)) {
                dragged = true;
                root.marqueeActive = true;
            }
            if (root.marqueeActive) {
                root.updateMarqueeSelection();
            }
        }

        onReleased: (mouse) => {
            if (mouse.button !== Qt.LeftButton) return;
            if (root.marqueeActive) {
                root.marqueeActive = false;
                root.syncSelectionVisuals();
            } else if (!dragged) {
                root.clearSelection();
            }
        }
    }

    // Rubber-band marquee selection rectangle
    Rectangle {
        visible: root.marqueeActive
        z: 9975
        x: Math.min(root.marqueeStartX, root.marqueeCurX)
        y: Math.min(root.marqueeStartY, root.marqueeCurY)
        width: Math.abs(root.marqueeCurX - root.marqueeStartX)
        height: Math.abs(root.marqueeCurY - root.marqueeStartY)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.primary, 0.14)
        border.width: 1
        border.color: Theme.primary
    }

    // Left-click outside dismisses context menu.
    MouseArea {
        anchors.fill: parent
        visible: root.menuOpen
        acceptedButtons: Qt.LeftButton
        z: 9998
        onClicked: root.menuOpen = false
    }

    Item {
        id: widgetsLayer
        anchors.fill: parent
        visible: Config.desktopWidgetsEnabled
        z: 1

        // Dynamically lazy-load ONLY enabled widgets from the 34-widget catalog (zero RAM when disabled)
        Repeater {
            id: widgetRepeater
            model: Catalog.WIDGETS

            delegate: Loader {
                id: widgetLoader
                required property var modelData
                readonly property var cfg: {
                    const _rev = Config.desktopLayoutRevision;
                    return Config.getWidgetConfigForScreen(root.screenName, modelData.id);
                }

                active: Config.desktopWidgetsEnabled && !!cfg.enabled
                asynchronous: false
                source: active ? Qt.resolvedUrl(modelData.file) : ""

                function syncItem() {
                    if (!item) return;
                    item.boundsWidth = root.width;
                    item.boundsHeight = root.height;
                    root.applyWidgetConfig(item, cfg);
                }

                onLoaded: {
                    syncItem();
                    item.selected = Qt.binding(function () { return root.selectedKeys.indexOf("w:" + widgetLoader.modelData.id) >= 0; });
                    item.snapCallback = function (it, rx, ry, w, h) {
                        return root.computeSnap(it, rx, ry, w, h);
                    };
                    item.dragEnded.connect(root.clearSnapGuides);
                    item.activated.connect(function () { root.bringToFront(widgetLoader); });
                    item.selectionToggled.connect(function () { root.toggleKeySelection("w:" + widgetLoader.modelData.id); });
                    item.groupDragStarted.connect(function () { root.beginGroupDrag(); });
                    item.groupDragMoved.connect(function (dx, dy) { root.moveGroupDrag("w:" + widgetLoader.modelData.id, dx, dy); });
                    item.groupDragEnded.connect(function () { root.finishGroupDrag(); });
                    item.wantsKeyboardFocusChanged.connect(root.refreshWidgetKeyboardFocus);
                    item.closeRequested.connect(function () {
                        Config.updateWidgetForScreen(root.screenName, widgetLoader.modelData.id, { enabled: false });
                    });
                    item.geometryCommitted.connect(function (gx, gy, gw, gh, gExp) {
                        Config.updateWidgetForScreen(root.screenName, widgetLoader.modelData.id, {
                            x: gx, y: gy, width: gw, height: gh, expanded: gExp
                        });
                    });
                    root.refreshWidgetKeyboardFocus();
                }

                onActiveChanged: {
                    if (!active) root.refreshWidgetKeyboardFocus();
                }

                onCfgChanged: syncItem()

                Connections {
                    target: root
                    function onWidthChanged() { widgetLoader.syncItem(); }
                    function onHeightChanged() { widgetLoader.syncItem(); }
                }
            }
        }

        // ---- Pinned Desktop Folder Widgets
        Repeater {
            id: folderRepeater
            model: {
                const _rev = Config.desktopLayoutRevision;
                return Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
            }

            delegate: FolderWidget {
                id: folderCard
                required property var modelData

                folderId: String(modelData.id || "folder")
                folderLabel: String(modelData.label || "Folder")
                rootPath: String(modelData.path || (Config.homeDir + "/Desktop"))
                folderIcon: String(modelData.icon || "󰉋")
                folderColorKey: String(modelData.colorKey || "#4A90E2")
                boundsWidth: root.width
                boundsHeight: root.height
                selected: root.selectedKeys.indexOf("f:" + folderId) >= 0
                adaptiveLightBg: {
                    const e = root.folderContrastEntry(folderId);
                    return e ? !!e.isLight : !Theme.isDark;
                }
                adaptiveBusyBg: {
                    const e = root.folderContrastEntry(folderId);
                    return !!(e && e.busy);
                }
                adaptiveSplitBg: {
                    const e = root.folderContrastEntry(folderId);
                    return !!(e && e.split);
                }
                visible: !!modelData.enabled

                function syncFolder() {
                    if (!root || !folderCard || !modelData) return;
                    boundsWidth = root.width;
                    boundsHeight = root.height;
                    root.applyWidgetConfig(folderCard, modelData);
                    root.scheduleFolderContrast(false);
                }

                Component.onCompleted: {
                    syncFolder();
                    Qt.callLater(syncFolder);
                }

                onModelDataChanged: syncFolder()

                Connections {
                    target: root
                    function onWidthChanged() { folderCard.syncFolder(); }
                    function onHeightChanged() { folderCard.syncFolder(); }
                }

                Connections {
                    target: Config
                    function onIsLoadedChanged() { folderCard.syncFolder(); }
                }

                snapCallback: function (it, rx, ry, w, h) {
                    return root.computeSnap(it, rx, ry, w, h);
                }
                onDragEnded: root.clearSnapGuides()
                onActivated: root.bringToFront(folderCard)
                onSelectionToggled: root.toggleKeySelection("f:" + folderCard.folderId)
                onGroupDragStarted: root.beginGroupDrag()
                onGroupDragMoved: (dx, dy) => root.moveGroupDrag("f:" + folderCard.folderId, dx, dy)
                onGroupDragEnded: root.finishGroupDrag()
                onWantsKeyboardFocusChanged: root.refreshWidgetKeyboardFocus()
                onCloseRequested: Config.updateDesktopFolder(folderCard.folderId, { enabled: false })
                onRemoveRequested: Config.removeDesktopFolder(folderCard.folderId)
                onGeometryCommitted: (gx, gy, gw, gh, gExp) => {
                    Config.updateDesktopFolder(folderCard.folderId, {
                        x: gx, y: gy, width: gw, height: gh, expanded: gExp
                    });
                    root.scheduleFolderContrast(false);
                }
            }
        }
    }

    // Live magnetic snap guide lines + coordinate badge (zero cost when idle)
    Item {
        anchors.fill: parent
        z: 9990
        visible: root.snapGuideX >= 0 || root.snapGuideY >= 0 || root.snapBadgeText.length > 0

        Rectangle {
            visible: root.snapGuideX >= 0
            x: Math.round(root.snapGuideX)
            y: 0
            width: 1
            height: parent.height
            color: Theme.alpha(Theme.primary, 0.78)
        }
        Rectangle {
            visible: root.snapGuideY >= 0
            x: 0
            y: Math.round(root.snapGuideY)
            width: parent.width
            height: 1
            color: Theme.alpha(Theme.primary, 0.78)
        }
        Rectangle {
            visible: root.snapBadgeText.length > 0
            x: root.snapBadgeX
            y: root.snapBadgeY
            width: snapLbl.implicitWidth + 14
            height: 20
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface, 0.94)
            border.width: 1
            border.color: Theme.primary
            Text {
                id: snapLbl
                anchors.centerIn: parent
                text: root.snapBadgeText
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
            }
        }
    }

    // ---- Floating Multi-Selection Toolbar & Live Draggable Equal-Spacing Scrubber ----
    Rectangle {
        id: selectionBar
        visible: root.selectedKeys.length >= 2 && !root.marqueeActive
        z: 9992
        width: selRow.implicitWidth + 16
        height: 36
        x: Math.max(14, Math.min(root.width - width - 14, root.selectionBounds.x + root.selectionBounds.w / 2 - width / 2))
        y: {
            const topSafe = Config.barHeight + Config.barMargin + Theme.popupGapTop;
            const above = root.selectionBounds.y - height - 10;
            if (above >= topSafe) return above;
            return Math.min(root.height - height - 14, root.selectionBounds.y + root.selectionBounds.h + 10);
        }
        radius: Theme.popupRadius
        color: Theme.alpha(Theme.surface, 0.96)
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        RowLayout {
            id: selRow
            anchors.centerIn: parent
            spacing: 6

            // Selection count badge
            Rectangle {
                Layout.preferredWidth: cntLbl.implicitWidth + 12
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.primary, 0.20)
                border.width: 1; border.color: Theme.alpha(Theme.primary, 0.5)
                Text {
                    id: cntLbl; anchors.centerIn: parent
                    text: root.selectedKeys.length + " selected"
                    color: Theme.primary
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }
            }

            // One-click Equal Space Horizontal
            Rectangle {
                Layout.preferredWidth: spHLbl.implicitWidth + 14
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: spHM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: spHM.containsMouse ? Theme.primary : Theme.outline_variant
                Text {
                    id: spHLbl; anchors.centerIn: parent
                    text: "󰘞 Space H"
                    color: spHM.containsMouse ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }
                MouseArea {
                    id: spHM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.distributeEqually("h")
                }
            }

            // One-click Equal Space Vertical
            Rectangle {
                Layout.preferredWidth: spVLbl.implicitWidth + 14
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: spVM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: spVM.containsMouse ? Theme.primary : Theme.outline_variant
                Text {
                    id: spVLbl; anchors.centerIn: parent
                    text: "󰘟 Space V"
                    color: spVM.containsMouse ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }
                MouseArea {
                    id: spVM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.distributeEqually("v")
                }
            }

            // Live Draggable Equal-Spacing Handle (press & drag horizontally to scrub exact equal gap)
            Rectangle {
                Layout.preferredWidth: dragGapLbl.implicitWidth + 16
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: root.spacingDragging ? Theme.primary : (dragGapM.containsMouse ? Theme.alpha(Theme.primary, 0.25) : Theme.background)
                border.width: 1
                border.color: (root.spacingDragging || dragGapM.containsMouse) ? Theme.primary : Theme.outline

                Text {
                    id: dragGapLbl; anchors.centerIn: parent
                    text: (root.activeSpacingAxis === "h" ? "↔" : "↕") + " Gap " + root.activeSpacingPx + "px"
                    color: root.spacingDragging ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }

                MouseArea {
                    id: dragGapM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.SizeHorCursor
                    property real startMouseX: 0
                    property int startGap: 16
                    onPressed: (mouse) => {
                        const pt = mapToItem(root, mouse.x, mouse.y);
                        startMouseX = pt.x;
                        root.beginLiveSpacing(root.activeSpacingAxis);
                        startGap = root.activeSpacingPx;
                    }
                    onPositionChanged: (mouse) => {
                        if (!root.spacingDragging) return;
                        const pt = mapToItem(root, mouse.x, mouse.y);
                        const delta = Math.round((pt.x - startMouseX) * 0.6);
                        root.updateLiveSpacing(startGap + delta);
                    }
                    onReleased: root.endLiveSpacing()
                }
            }

            // Align Top
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: alTM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰘡"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: alTM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.alignSelection("top") }
            }

            // Align Left
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: alLM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰘠"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: alLM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.alignSelection("left") }
            }

            // Tidy Grid
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: grdM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰕰"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: grdM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.alignSelection("grid") }
            }

            // Clear selection
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: clrSelM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "✕"; color: clrSelM.containsMouse ? Theme.error : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { id: clrSelM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clearSelection() }
            }
        }
    }

    // Subtle floating "Widgets" customize pill in bottom-right corner of desktop (hideable in Config)
    Rectangle {
        id: customizePill
        visible: Config.showDesktopWidgetsButton
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 16
        z: 20
        width: pillRow.implicitWidth + 18
        height: 28
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.surface, pillMouse.containsMouse ? 0.94 : 0.62)
        border.width: 1
        border.color: pillMouse.containsMouse ? Theme.primary : Theme.alpha(Theme.outline_variant, 0.7)

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }

        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 6
            Text {
                text: "󰕮"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: 13
            }
            Text {
                text: "Widgets"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.pickerRequested()
        }
    }

    // Right-click desktop context menu
    Rectangle {
        id: contextMenu
        visible: root.menuOpen
        z: 9999
        width: 256
        height: menuColumn.implicitHeight + 18
        radius: Theme.popupRadius
        color: Theme.surface
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        Column {
            id: menuColumn
            anchors.fill: parent
            anchors.margins: 8
            spacing: 3

            Text {
                text: "DESKTOP"
                leftPadding: 10
                topPadding: 7
                bottomPadding: 7
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: addFolderAction.containsMouse ? Theme.alpha(Theme.primary, 0.18) : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰉋  Add folder to Desktop…"
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                }
                MouseArea {
                    id: addFolderAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const px = Math.round(root.lastContextX - 48);
                        const py = Math.round(root.lastContextY - 51);
                        root.releaseDesktopFocus();
                        root.openFolderPortal(px, py);
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: pasteFolderAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰅌  Paste folder to Desktop"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: pasteFolderAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const px = Math.round(root.lastContextX - 48);
                        const py = Math.round(root.lastContextY - 51);
                        root.releaseDesktopFocus();
                        root.pasteFolderFromClipboard(px, py);
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.outline_variant
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: pickerAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰕮  Customize widgets…"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: pickerAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.releaseDesktopFocus();
                        root.pickerRequested();
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: autoHideAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: Config.autoHideBar ? "󰘕  Pin top bar" : "󰘔  Auto-hide top bar"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: autoHideAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Config.set("autoHideBar", !Config.autoHideBar);
                        root.menuOpen = false;
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.outline_variant
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: wallpaperAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰸉  Change wallpaper…"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: wallpaperAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.releaseDesktopFocus();
                        root.wallpaperRequested();
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: configAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰒓  Open Quickshell config"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: configAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.releaseDesktopFocus();
                        Quickshell.execDetached([Config.terminalCmd, "-e", "nvim", Config.configDir]);
                    }
                }
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.menuOpen
        onActivated: root.menuOpen = false
    }

    Shortcut {
        sequence: "Ctrl+V"
        enabled: root.menuOpen
        onActivated: {
            const px = Math.round(root.lastContextX - 48);
            const py = Math.round(root.lastContextY - 51);
            root.releaseDesktopFocus();
            root.pasteFolderFromClipboard(px, py);
        }
    }
}
