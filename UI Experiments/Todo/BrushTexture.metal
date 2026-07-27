#include <SwiftUI/SwiftUI.h>
#include <metal_stdlib>

using namespace metal;

// A small value-noise function for static charcoal texture.
float brushNoise(float2 point) {
    return fract(sin(dot(point, float2(127.1, 311.7))) * 43758.5453123);
}

[[ stitchable ]] half4 charcoalThickness(
    float2 position,
    SwiftUI::Layer layer,
    float thicknessWobble
) {
    // The alpha gradient points perpendicular to the local stroke direction.
    float alphaLeft = layer.sample(position + float2(-1.0, 0.0)).a;
    float alphaRight = layer.sample(position + float2(1.0, 0.0)).a;
    float alphaUp = layer.sample(position + float2(0.0, -1.0)).a;
    float alphaDown = layer.sample(position + float2(0.0, 1.0)).a;
    float2 gradient = float2(alphaRight - alphaLeft, alphaDown - alphaUp);
    float gradientLength = max(length(gradient), 0.0001);
    float2 normal = gradient / gradientLength;

    float primaryWave = sin(position.x * 0.12);
    float secondaryWave = sin(position.x * 0.28 + 1.7) * 0.25;
    float variation = primaryWave + secondaryWave;
    float expansion = variation * thicknessWobble * 5.0;

    // The smooth mixed wave alternates between local expansion and thinning.
    return layer.sample(position + normal * expansion);
}

[[ stitchable ]] half4 charcoalGrain(
    float2 position,
    half4 color,
    float grainScale,
    float dryness
) {
    // Charcoal has frequent dry gaps while the remaining pigment stays black.
    float grain = brushNoise(floor(position * grainScale));
    float drySpot = step(1.0 - dryness, grain);

    color.a *= half(1.0 - drySpot);

    return color;
}
