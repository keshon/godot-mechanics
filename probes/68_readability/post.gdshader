shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;
uniform int levels = 256;
uniform bool dither = false;
const float BAYER[16] = float[16](
    0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
    3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0
);
void fragment() {
    vec3 color = texture(screen_tex, SCREEN_UV).rgb;
    if (levels < 256) {
        float steps = float(max(levels - 1, 1));
        if (dither) {
            ivec2 pixel = ivec2(FRAGCOORD.xy) % 4;
            color += (BAYER[pixel.y * 4 + pixel.x] / 16.0 - 0.5) / steps;
        }
        color = clamp(floor(color * steps + 0.5) / steps, 0.0, 1.0);
    }
    COLOR = vec4(color, 1.0);
}
