#version 300 es
precision mediump float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

// Cozy evening (~3400K) blue-light filter for Hyprland
void main() {
    vec4 c = texture(tex, v_texcoord);
    c.rgb *= vec3(1.0, 0.82, 0.62);
    fragColor = c;
}
