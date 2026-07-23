precision highp float;

uniform vec3 uCameraPosition;

uniform float uMorph;
uniform float uTwist;
uniform float uTime;
uniform float uCavityRadius;
uniform float uRelicScale;
uniform float uGlowStrength;
uniform float uSurfaceDisplacement;
uniform float uFogDensity;

varying vec3 vWorldPosition;

const int MAX_STEPS = 160;

const float MAX_DISTANCE = 30.0;
const float SURFACE_EPSILON = 0.002;
const float MINIMUM_STEP = 0.0005;
const float STEP_SAFETY = 0.45;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

const float MATERIAL_RELIC = 1.0;
const float MATERIAL_REPEATED_RELIC = 2.0;
const float RELIC_PALETTE_COUNT = 4.0;

const float CAMERA_RAY_OFFSET = 0.02;

/********************************   Utilities   **********************************/

struct RelicPalette {
    vec3 exteriorColor;
    vec3 cavityColor;
    vec3 rimColor;
    vec3 specularColor;
    vec3 emissionColor;
    vec3 fogColor;
};

RelicPalette getRelicPalette(float paletteIndex) {

    if(paletteIndex < 0.5) {

        return RelicPalette(vec3(0.08, 0.04, 0.14),  // exterior
        vec3(0.22, 0.10, 0.34),  // cavity
        vec3(0.10, 0.88, 1.00),  // rim
        vec3(0.82, 0.72, 1.00),  // specular
        vec3(0.95, 0.18, 1.00),  // emission
        vec3(0.006, 0.002, 0.018) // fog
        );
    }

    if(paletteIndex < 1.5) {

        return RelicPalette(vec3(0.10, 0.12, 0.03),  // exterior
        vec3(0.26, 0.34, 0.06),  // cavity
        vec3(0.62, 0.28, 1.00),  // rim
        vec3(0.85, 1.00, 0.72),  // specular
        vec3(0.00, 0.95, 0.85),  // emission
        vec3(0.008, 0.012, 0.002) // fog
        );
    }

    if(paletteIndex < 2.5) {

        return RelicPalette(vec3(0.16, 0.08, 0.04),  // exterior
        vec3(0.34, 0.14, 0.06),  // cavity
        vec3(0.42, 0.92, 1.00),  // rim
        vec3(1.00, 0.85, 0.62),  // specular
        vec3(1.00, 0.34, 0.08),  // emission
        vec3(0.018, 0.006, 0.002) // fog
        );
    }

    return RelicPalette(vec3(0.03, 0.08, 0.15),  // exterior
    vec3(0.20, 0.18, 0.08),  // cavity
    vec3(0.16, 0.72, 1.00),  // rim
    vec3(0.88, 0.94, 1.00),  // specular
    vec3(1.0, 0.18, 0.18),  // emission
    vec3(0.002, 0.008, 0.018) // fog
    );
}

mat2 rotate2D(float angle) {
    float sine = sin(angle);
    float cosine = cos(angle);

    return mat2(cosine, -sine, sine, cosine);
}

float hash31(vec3 p) {
    return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) *
        43758.5453123);
}

float getRelicPaletteIndex(float materialId, float variation) {
    if(materialId < 1.5) {
        return 2.0;
    }

    float paletteSeed = variation;

    return min(floor(paletteSeed * RELIC_PALETTE_COUNT), RELIC_PALETTE_COUNT - 1.0);
}

vec4 createSceneData(
    float distance,
    float materialId,
    float cavityMask,
    float variation
) {
    return vec4(distance, materialId, cavityMask, variation);
}

vec4 unionSceneData(
    vec4 sceneA,
    vec4 sceneB
) {
    return sceneA.x < sceneB.x ? sceneA : sceneB;
}

/********************************   SDF Primitives   **********************************/

float sdSphere(
    vec3 p,
    float radius
) {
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

    return length(q) -
        minorRadius;
}

/********************************   SDF Combinations   **********************************/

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

vec2 smoothSubtractionData(
    float baseDistance,
    float cutterDistance,
    float smoothness
) {
    float cavityMask = clamp(0.5 -
        0.5 *
        (cutterDistance +
        baseDistance) /
        smoothness, 0.0, 1.0);

    float distance = mix(baseDistance, -cutterDistance, cavityMask) +
        smoothness *
        cavityMask *
        (1.0 - cavityMask);

    return vec2(distance, cavityMask);
}

/********************************   Domain Deformation   **********************************/

vec3 twistY(
    vec3 p,
    float amount
) {
    float angle = p.y * amount;

    p.xz = rotate2D(angle) *
        p.xz;

    return p;
}

/********************************   Surface Pattern   **********************************/

float getSurfacePatternXYZWave(
    vec3 p,
    float time
) {
    float waveX = sin(p.x * 8.0 +
        time * 0.6);

    float waveY = sin(p.y * 7.0 -
        time * 0.75);

    float waveZ = sin(p.z * 9.0 +
        time * 0.85);

    return waveX *
        waveY *
        waveZ;
}

/********************************   Original Relic   **********************************/

vec4 mapParametricRelicData(
    vec3 p,
    float morph,
    float twist,
    float time
) {
    vec3 q = twistY(p, twist);

    float sphereDistance = sdSphere(q, 0.75);

    float boxDistance = sdRoundBox(q, vec3(0.7), 0.18);

    float bodyDistance = mix(sphereDistance, boxDistance, morph);

    vec3 torusPosition = q -
        vec3(0.0, 0.12, 0.0);

    torusPosition.yz = rotate2D(0.45) *
        torusPosition.yz;

    float torusDistance = sdTorus(torusPosition, vec2(0.62, 0.16));

    float relicDistance = smoothUnion(bodyDistance, torusDistance, 0.18);

    float cavityDistance = sdSphere(p, uCavityRadius);

    vec2 carvedRelic = smoothSubtractionData(relicDistance, cavityDistance, 0.08);

    float surfacePattern = getSurfacePatternXYZWave(q, time);

    float finalDistance = carvedRelic.x +
        surfacePattern *
        uSurfaceDisplacement;

    float variation = surfacePattern *
        0.5 +
        0.5;

    return createSceneData(finalDistance, MATERIAL_RELIC, carvedRelic.y, variation);
}

vec4 mapRelicData(vec3 p) {
    return mapParametricRelicData(p, uMorph, uTwist, uTime);
}

/********************************   Depth Repeated Vortex Relic   **********************************/

vec4 mapVortexRelics(vec3 p) {
    const float sectorCount = 16.0;
    const float depthSpacing = 1.3;
    const float outerRadius = 5.5;
    const float innerRadius = 1.5;

    const float spiralStrength = 0.9;

    const float flySpeed = 2.5;
    const float vortexCycleLength = 100.0;

    vec3 q = p;

    float travelDistance = uTime * flySpeed;
    q.z -= travelDistance;

    float depthId = floor((q.z +
        depthSpacing * 0.5) /
        depthSpacing);

    float localDepth = mod(q.z +
        depthSpacing * 0.5, depthSpacing) -
        depthSpacing * 0.5;

    float cellDepth = depthId *
        depthSpacing;

    float wrappedCellDepth = mod(cellDepth, vortexCycleLength);

    if(wrappedCellDepth < 0.0) {
        wrappedCellDepth += vortexCycleLength;
    }

    float normalizedDepth = wrappedCellDepth /
        vortexCycleLength;

    float depthCurve = pow(normalizedDepth, 1.35);

    float tunnelRadius = mix(outerRadius, innerRadius, depthCurve);

    float depthScale = mix(1.0, 0.42, depthCurve);

    float relicScale = max(uRelicScale *
        depthScale, 0.001);

    float spiralOffset = mod(depthId *
        spiralStrength, TAU);

    float radialDistance = length(q.xy);

    float worldAngle = atan(q.y, q.x);

    float shiftedAngle = worldAngle -
        spiralOffset;

    float wrappedAngle = mod(shiftedAngle, TAU);

    if(wrappedAngle < 0.0) {
        wrappedAngle += TAU;
    }

    float sectorAngle = TAU /
        sectorCount;

    float sectorId = floor((wrappedAngle +
        sectorAngle * 0.5) /
        sectorAngle);

    sectorId = mod(sectorId, sectorCount);

    float localAngle = mod(wrappedAngle +
        sectorAngle * 0.5, sectorAngle) -
        sectorAngle * 0.5;

    vec3 cellId = vec3(sectorId, depthId, 0.0);

    float cellVariation = hash31(cellId);

    float cellPhase = uTime * 0.8 +
        cellVariation * TAU +
        depthId * 0.21 +
        sectorId * 0.17;

    vec3 localPosition = vec3(cos(localAngle) *
        radialDistance -
        tunnelRadius, sin(localAngle) *
        radialDistance, localDepth);

    localPosition.xz = rotate2D(-PI * 0.5) *
        localPosition.xz;

    float spinSpeed = mix(0.35, 1.1, cellVariation);

    float spinAngle = uTime * spinSpeed +
        cellVariation * TAU;

    localPosition.xy = rotate2D(spinAngle) *
        localPosition.xy;

    float wobbleX = sin(cellPhase * 1.37) *
        0.18;

    float wobbleY = cos(cellPhase * 1.11 +
        cellVariation * 3.0) *
        0.14;

    localPosition.yz = rotate2D(wobbleX) *
        localPosition.yz;

    localPosition.xz = rotate2D(wobbleY) *
        localPosition.xz;

    float localMorph = clamp(uMorph +
        sin(cellPhase * 0.63) *
        0.12, 0.0, 1.0);

    float localTwist = uTwist *
        mix(0.75, 1.25, cellVariation);

    float localTime = uTime +
        cellVariation *
        TAU;

    vec4 relicData = mapParametricRelicData(localPosition /
        relicScale, localMorph, localTwist, localTime);

    relicData.x *= relicScale;

    relicData.y = MATERIAL_REPEATED_RELIC;

    relicData.w = cellVariation;

    return relicData;
}
/********************************   Scene Mapping   **********************************/

vec4 mapSceneData(vec3 p) {
    vec4 centralRelic = mapRelicData(p);

    vec4 vortexRelics = mapVortexRelics(p);

    return unionSceneData(centralRelic, vortexRelics);
}

float mapScene(vec3 p) {
    return mapSceneData(p).x;
}

/********************************   Surface Normal   **********************************/

vec3 calculateNormal(vec3 p) {
    const float offset = 0.0015;

    float distanceX = mapScene(p +
        vec3(offset, 0.0, 0.0)) -
        mapScene(p -
        vec3(offset, 0.0, 0.0));

    float distanceY = mapScene(p +
        vec3(0.0, offset, 0.0)) -
        mapScene(p -
        vec3(0.0, offset, 0.0));

    float distanceZ = mapScene(p +
        vec3(0.0, 0.0, offset)) -
        mapScene(p -
        vec3(0.0, 0.0, offset));

    return normalize(vec3(distanceX, distanceY, distanceZ));
}

/********************************   Raymarching   **********************************/

float raymarch(
    vec3 rayOrigin,
    vec3 rayDirection,
    float startDistance,
    float maximumDistance
) {
    float travelledDistance = startDistance;

    for(int i = 0; i < MAX_STEPS; i++) {
        vec3 currentPosition = rayOrigin +
            rayDirection *
            travelledDistance;

        float distanceToScene = mapScene(currentPosition);

        float absoluteDistance = abs(distanceToScene);

        if(absoluteDistance <
            SURFACE_EPSILON) {
            return travelledDistance;
        }

        float stepDistance = max(absoluteDistance *
            STEP_SAFETY, MINIMUM_STEP);

        travelledDistance += stepDistance;

        if(travelledDistance >
            maximumDistance) {
            break;
        }
    }

    return -1.0;
}

/********************************   Shading  **********************************/

void main(void) {
    vec3 rayOrigin = uCameraPosition;

    vec3 rayDirection = normalize(vWorldPosition -
        rayOrigin);

    float maximumRayDistance = min(length(vWorldPosition -
        rayOrigin), MAX_DISTANCE);

    float hitDistance = raymarch(rayOrigin, rayDirection, CAMERA_RAY_OFFSET, maximumRayDistance);

    if(hitDistance < 0.0) {
        discard;
    }

    vec3 hitPosition = rayOrigin +
        rayDirection *
        hitDistance;

    vec4 hitData = mapSceneData(hitPosition);

    float materialId = hitData.y;

    float cavityMask = hitData.z;

    float variation = hitData.w;

    vec3 normal = calculateNormal(hitPosition);

    vec3 lightDirection = normalize(uCameraPosition +
        vec3(0.0, 2.0, 0.0) -
        hitPosition);

    vec3 viewDirection = -rayDirection;

    vec3 halfDirection = normalize(lightDirection +
        viewDirection);

    float ambientIntensity = 0.08;
    float diffuseIntensity = 2.0;
    float diffuseFactor = max(dot(normal, lightDirection), 0.0);

    float specularPower = 128.0;
    float specularIntensity = 0.6;
    float specularFactor = pow(max(dot(normal, halfDirection), 0.0), specularPower);

    float fresnelPower = 3.0;
    float fresnelIntensity = 0.7;
    float fresnelFactor = pow(1.0 -
        max(dot(normal, viewDirection), 0.0), fresnelPower);

    float paletteIndex = getRelicPaletteIndex(materialId, variation);

    RelicPalette palette = getRelicPalette(paletteIndex);

    vec3 exteriorColor = palette.exteriorColor;

    vec3 cavityBaseColor = palette.cavityColor;

    vec3 rimColor = palette.rimColor;

    vec3 specularColor = palette.specularColor;

    vec3 emissionColor = palette.emissionColor;

    vec3 fogColor = palette.fogColor;

    vec3 baseColor = mix(exteriorColor, cavityBaseColor, cavityMask);

    float emissionStrength = 0.2;

    vec3 color = baseColor *
        (ambientIntensity +
        diffuseFactor *
        diffuseIntensity);

    color += specularColor *
        specularFactor *
        specularIntensity;

    color += rimColor *
        fresnelFactor *
        fresnelIntensity;

    if(materialId <
        2.5) {
        float relicActivation = 1.0;

        float energyBands = sin(hitPosition.y *
            18.0 -
            uTime *
            2.0 +
            variation *
            TAU) *
            0.5 +
            0.5;

        energyBands = smoothstep(0.55, 0.95, energyBands);

        float energyPulse = 0.8 +
            sin(uTime * 1.7 +
            variation *
            TAU) *
            0.2;

        float cavityEmission = cavityMask *
            (0.35 +
            energyBands *
            0.9 +
            relicActivation *
            1.1) *
            energyPulse;

        color += emissionColor *
            cavityEmission *
            uGlowStrength;
    }

    color += emissionColor *
        emissionStrength *
        uGlowStrength;

    if(materialId > 1.5) {
        float fogFactor = 1.0 -
            exp(-hitDistance *
            hitDistance *
            uFogDensity);

        fogFactor = clamp(fogFactor, 0.0, 1.0);

        color = mix(color, fogColor, fogFactor);
    }

    gl_FragColor = vec4(color, 1.0);
}
