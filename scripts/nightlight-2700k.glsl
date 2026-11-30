#version 300 es
precision mediump float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

// Deep night (~2700K) blue-light filter for Hyprland
void main() {
    vec4 c = texture(tex, v_texcoord);
    c.rgb *= vec3(1.0, 0.72, 0.46);
    fragColor = c;
}
