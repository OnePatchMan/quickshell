#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float progressRatio;
    float isPlaying;
    float uWidth;
    float uHeight;
};

void main() {
    float x = qt_TexCoord0.x * uWidth;
    float y = (qt_TexCoord0.y - 0.5) * uHeight;
    float wPlayed = clamp(uWidth * progressRatio, 0.0, uWidth);

    if (x > wPlayed || wPlayed <= 4.0 || x < 0.0) {
        fragColor = vec4(0.0);
        return;
    }

    float playFactor = isPlaying > 0.5 ? 1.0 : 0.25;
    float taper = min(1.0, (wPlayed - x) / 16.0) * min(1.0, x / 8.0);

    float h1 = sin(x * 0.045 - phase) * 0.62 + cos(x * 0.08 + phase * 2.0) * 0.38;
    float amp1 = max(0.5, (h1 * 0.5 + 0.5) * 14.0 * taper * playFactor);

    float taper2 = min(1.0, (wPlayed - x) / 18.0) * min(1.0, x / 10.0);
    float h2 = sin(x * 0.038 + phase * 2.0) * 0.58 + cos(x * 0.075 - phase) * 0.42;
    float amp2 = max(0.3, (h2 * 0.5 + 0.5) * 9.5 * taper2 * playFactor);

    float absY = abs(y);
    vec4 col = vec4(0.0);

    // Слой 1: Основная прозрачная волна (#705A55: 112, 90, 85, мягкая прозрачность alpha 0.20)
    if (absY <= amp1) {
        float edge = clamp(amp1 - absY, 0.0, 1.0);
        col = vec4(0.439, 0.353, 0.333, 0.20 * edge);
    }

    // Слой 2: Внутренняя светлая гармоника (#EDE0DC: 237, 224, 220, мягкая прозрачность alpha 0.10)
    if (absY <= amp2) {
        float edge2 = clamp(amp2 - absY, 0.0, 1.0);
        vec4 col2 = vec4(0.929, 0.878, 0.863, 0.10 * edge2);
        // Alpha blending: col2 over col
        col = col2 + col * (1.0 - col2.a);
    }

    // Контуры гребней (верхний и нижний тонкий мягкий контур: #EDE0DC, alpha 0.22)
    float contourDist = abs(absY - amp1);
    if (contourDist < 1.0) {
        float cEdge = (1.0 - contourDist) * 0.22;
        vec4 strokeCol = vec4(0.929, 0.878, 0.863, cEdge);
        col = strokeCol + col * (1.0 - strokeCol.a);
    }

    fragColor = col * qt_Opacity;
}
