precision highp float;

uniform vec3 uCameraPosition;
uniform float uMorph;
uniform float uTwist;
uniform float uTime;
uniform float uGlowStrength;

varying vec3 vWorldPosition;

const int MAX_STEPS = 96;
const float MAX_DISTANCE = 20.0;
const float SURFACE_EPSILON = 0.001;

float sdSphere(vec3 p, float radius) {
    return length(p) - radius;
}

float sdRoundBox(
    vec3 p,
    vec3 halfSize,
    float radius
) {
    vec3 q = abs(p) -
        halfSize +
        radius;

    float outsideDistance = length(max(q, 0.0));

    float insideDistance = min(max(q.x, max(q.y, q.z)), 0.0);

    return outsideDistance +
        insideDistance -
        radius;
}

float sdTorus(
    vec3 p,
    vec2 dimensions
) {
    float majorRadius = dimensions.x;
    float minorRadius = dimensions.y;

    vec2 q = vec2(length(p.xz) - majorRadius, p.y);

    return length(q) - minorRadius;
}

float smoothUnion(
    float distanceA,
    float distanceB,
    float smoothness
) {
    float h = clamp(0.5 +
        0.5 *
        (distanceB - distanceA) /
        smoothness, 0.0, 1.0);

    return mix(distanceB, distanceA, h) -
        smoothness *
        h *
        (1.0 - h);
}

mat2 rotate2D(float angle) {
    float sine = sin(angle);
    float cosine = cos(angle);

    return mat2(cosine, -sine, sine, cosine);
}

vec2 smoothSubtractionData(
    float baseDistance,
    float cutterDistance,
    float smoothness
) {
    float cavityMask = clamp(0.5 -
        0.5 *
        (cutterDistance + baseDistance) /
        smoothness, 0.0, 1.0);

    float distance = mix(baseDistance, -cutterDistance, cavityMask) +
        smoothness *
        cavityMask *
        (1.0 - cavityMask);

    return vec2(distance, cavityMask);
}

// float getSurfacePatternVerticalWave(
//     vec3 p,
//     float time
// ) {
//     float horizontalBands = sin(p.y * 14.0 - time * 1.2);
//     float radialVariation = sin(length(p.xz) * 12.0 + time * 0.5);
//     return horizontalBands *
//         radialVariation;
// }

float getSurfacePatternXYZWave(
    vec3 p,
    float time
) {

    float waveX = sin(p.x * 8.0 + time * 0.6);

    float waveY = sin(p.y * 7.0 - time * 0.75);

    float waveZ = sin(p.z * 9.0 + time * 0.85);

    return waveX * waveY * waveZ;
}

vec3 twistY(vec3 p, float amount) {
    float angle = p.y * amount;

    p.xz = rotate2D(angle) * p.xz;

    return p;
}

vec2 mapSceneData(vec3 p) {
    vec3 q = twistY(p, uTwist);

    float sphereDistance = sdSphere(q, 0.75);

    float boxDistance = sdRoundBox(q, vec3(0.7), 0.18);

    float bodyDistance = mix(sphereDistance, boxDistance, uMorph);

    vec3 torusPosition = q - vec3(0.0, 0.12, 0.0);

    torusPosition.yz = rotate2D(0.45) *
        torusPosition.yz;

    float torusDistance = sdTorus(torusPosition, vec2(0.62, 0.16));

    float relicDistance = smoothUnion(bodyDistance, torusDistance, 0.18);

    vec3 cavityPosition = p - vec3(0.0, 0.15, 0.0);
    float cavityDistance = sdSphere(cavityPosition, 0.7);

    vec2 carvedRelic = smoothSubtractionData(relicDistance, cavityDistance, 0.08);

    float finalDistance = carvedRelic.x;
    float cavityMask = carvedRelic.y;

    float surfacePattern = getSurfacePatternXYZWave(q, uTime);
    finalDistance += surfacePattern * 0.058;

    return vec2(finalDistance, cavityMask);
}

float mapScene(vec3 p) {
    return mapSceneData(p).x;
}

vec3 calculateNormal(vec3 p) {
    const float offset = 0.001;

    float distanceX = mapScene(p + vec3(offset, 0.0, 0.0)) -
        mapScene(p - vec3(offset, 0.0, 0.0));

    float distanceY = mapScene(p + vec3(0.0, offset, 0.0)) -
        mapScene(p - vec3(0.0, offset, 0.0));

    float distanceZ = mapScene(p + vec3(0.0, 0.0, offset)) -
        mapScene(p - vec3(0.0, 0.0, offset));

    return normalize(vec3(distanceX, distanceY, distanceZ));
}

float raymarch(vec3 rayOrigin, vec3 rayDirection, float startDistance) {
    float travelledDistance = startDistance;

    for(int i = 0; i < MAX_STEPS; i++) {
        vec3 currentPosition = rayOrigin +
            rayDirection * travelledDistance;

        float distanceToScene = mapScene(currentPosition);

        if(distanceToScene < SURFACE_EPSILON) {
            return travelledDistance;
        }

        travelledDistance += distanceToScene * 0.7;

        if(travelledDistance > MAX_DISTANCE) {
            break;
        }
    }

    return -1.0;
}

void main(void) {
    vec3 rayOrigin = uCameraPosition;
    vec3 rayDirection = normalize(vWorldPosition - rayOrigin);
    float boxEntryDistance = length(vWorldPosition - rayOrigin);
    float hitDistance = raymarch(rayOrigin, rayDirection, boxEntryDistance);

    if(hitDistance < 0.0) {
        discard;
    }

    vec3 hitPosition = rayOrigin +
        rayDirection * hitDistance;

    vec3 normal = calculateNormal(hitPosition);
    vec3 lightDirection = normalize(vec3(-0.5, 0.8, -0.6));
    vec3 viewDirection = normalize(rayOrigin - hitPosition);
    vec3 halfDirection = normalize(lightDirection + viewDirection);

    vec2 hitData = mapSceneData(hitPosition);
    float cavityMask = hitData.y;

    vec3 exteriorColor = vec3(0.21, 0.2, 0.19);

    vec3 cavityBaseColor = vec3(0.22, 0.2, 0.2);
    vec3 cavityGlowColor = vec3(0.0, 1.0, 0.08);

    vec3 baseColor = mix(exteriorColor, cavityBaseColor, cavityMask);
    vec3 rimColor = vec3(0.0, 0.75, 1.0);

    vec3 specularColor = vec3(0.5, 0.9, 1.0);
    float specularFactor = pow(max(dot(normal, halfDirection), 0.0), 64.0);
    float specularIntensity = 0.8;

    float ambientIntensity = 0.08;
    float diffuseIntensity = 0.9;
    float diffuseFactor = max(dot(normal, lightDirection), 0.0);

    float fresnelIntensity = 0.7;
    float fresnelFactor = pow(1.0 -
        max(dot(normal, viewDirection), 0.0), 3.0);

    float energyBands = sin(hitPosition.y * 18.0 -
        uTime * 2.0) *
        0.5 +
        0.5;
    energyBands = smoothstep(0.55, 0.95, energyBands);

    float energyPulse = 0.8 +
        sin(uTime * 1.7) * 0.2;

    float cavityEmission = cavityMask *
        (0.65 +
        energyBands * 0.9) *
        energyPulse;

    vec3 color = baseColor *
        (ambientIntensity + diffuseFactor * diffuseIntensity);

    color += specularColor *
        specularFactor *
        specularIntensity;

    color += rimColor *
        fresnelFactor *
        fresnelIntensity;

    color += cavityGlowColor *
        cavityEmission *
        uGlowStrength;

    gl_FragColor = vec4(color, 1.0);
}