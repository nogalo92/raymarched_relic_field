precision highp float;

uniform vec3 uCameraPosition;

uniform float uMorph;
uniform float uTwist;
uniform float uTime;
uniform float uGlowStrength;
uniform float uSurfaceDisplacement;
uniform float uFogDensity;

varying vec3 vWorldPosition;

const int MAX_STEPS = 160;

const float MAX_DISTANCE = 30.0;
const float SURFACE_EPSILON = 0.001;
const float MINIMUM_STEP = 0.0005;
const float STEP_SAFETY = 0.45;

const float TAU = 6.28318530718;

const float MATERIAL_RELIC = 1.0;

/* -------------------------------------------------------------------------- */
/*                                  Utilities                                 */
/* -------------------------------------------------------------------------- */

mat2 rotate2D(float angle) {
    float sine = sin(angle);
    float cosine = cos(angle);

    return mat2(cosine, -sine, sine, cosine);
}

float positiveModulo(float value, float divisor) {
    return mod(mod(value, divisor) + divisor, divisor);
}

float hash31(vec3 p) {
    return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453123);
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

/* -------------------------------------------------------------------------- */
/*                               SDF primitives                               */
/* -------------------------------------------------------------------------- */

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

    return length(q) - minorRadius;
}

/* -------------------------------------------------------------------------- */
/*                              SDF combinations                              */
/* -------------------------------------------------------------------------- */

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
        (cutterDistance + baseDistance) /
        smoothness, 0.0, 1.0);

    float distance = mix(baseDistance, -cutterDistance, cavityMask) +
        smoothness *
        cavityMask *
        (1.0 - cavityMask);

    return vec2(distance, cavityMask);
}

vec4 carveCentralChamber(
    vec4 environmentData,
    vec3 worldPosition,
    float chamberRadius
) {
    float chamberBoundary = -sdSphere(worldPosition, chamberRadius);

    if(chamberBoundary > environmentData.x) {
        environmentData.x = chamberBoundary;
        environmentData.z = 0.0;
    }

    return environmentData;
}

/* -------------------------------------------------------------------------- */
/*                              Domain deformation                            */
/* -------------------------------------------------------------------------- */

vec3 twistY(
    vec3 p,
    float amount
) {
    float angle = p.y * amount;

    p.xz = rotate2D(angle) *
        p.xz;

    return p;
}

/* -------------------------------------------------------------------------- */
/*                               Surface pattern                              */
/* -------------------------------------------------------------------------- */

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

/* -------------------------------------------------------------------------- */
/*                              Original relic                                */
/* -------------------------------------------------------------------------- */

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

    float cavityDistance = sdSphere(p, 0.7);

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

/* -------------------------------------------------------------------------- */
/*                     Radially repeated helical relics                       */
/* -------------------------------------------------------------------------- */

vec4 mapRepeatedRelics(vec3 p) {
    /*
     * Main artistic controls.
     */
    const float sectorCount = 11.0;
    const float verticalSpacing = 2.35;
    const float baseRingRadius = 5.1;
    const float chamberRadius = 3.8;

    /*
     * Find the nearest repeated row on Y.
     */
    float rowId = floor((p.y + verticalSpacing * 0.5) /
        verticalSpacing);

    float localY = mod(p.y + verticalSpacing * 0.5, verticalSpacing) -
        verticalSpacing * 0.5;

    /*
     * Convert XZ into polar coordinates.
     */
    float radialDistance = length(p.xz);
    float worldAngle = atan(p.z, p.x);
    float sectorAngle = TAU / sectorCount;

    /*
     * Rotate each row relative to the previous row,
     * producing a rising helical arrangement.
     */
    float rowAngularOffset = rowId *
        sectorAngle *
        0.38;

    float shiftedAngle = worldAngle -
        rowAngularOffset;

    float sectorId = floor((shiftedAngle + sectorAngle * 0.5) /
        sectorAngle);

    float localAngle = mod(shiftedAngle + sectorAngle * 0.5, sectorAngle) -
        sectorAngle * 0.5;

    vec3 cellId = vec3(sectorId, rowId, 0.0);

    float cellVariation = hash31(cellId);

    /*
     * One deliberate missing sector per row.
     * The missing index advances by two sectors per row,
     * creating a visible spiral gap through the structure.
     */
    float spiralGapIndex = positiveModulo(sectorId + rowId * 2.0, sectorCount);

    bool isSpiralGap = spiralGapIndex < 0.5;

    /*
     * A small deterministic secondary omission breaks
     * the remaining regularity without looking noisy.
     */
    float secondaryMissingHash = hash31(cellId +
        vec3(17.3, 41.7, 9.2));

    bool isSecondaryGap = secondaryMissingHash < 0.08;

    bool isMissing = isSpiralGap ||
        isSecondaryGap;

    /*
     * If the cell is missing, return a conservative
     * distance to its closest angular or vertical border.
     * Returning MAX_DISTANCE here could skip neighboring cells.
     */
    if(isMissing) {
        float verticalBoundaryDistance = max(verticalSpacing * 0.5 - abs(localY), MINIMUM_STEP);

        float angularBoundaryDistance = max(radialDistance *
            (sectorAngle * 0.5 -
            abs(localAngle)), MINIMUM_STEP);

        float cellBoundaryDistance = min(verticalBoundaryDistance, angularBoundaryDistance);

        vec4 missingCellData = createSceneData(cellBoundaryDistance, MATERIAL_RELIC, 0.0, cellVariation);

        return carveCentralChamber(missingCellData, p, chamberRadius);
    }

    /*
     * Give each repeated relic an offset phase.
     */
    float cellPhase = uTime * 0.65 +
        sectorId * 0.72 +
        rowId * 1.13;

    /*
     * The ring subtly breathes inward and outward.
     */
    float radialWave = sin(cellPhase * 0.65) *
        0.28;

    float ringRadius = baseRingRadius +
        radialWave;

    /*
     * Fold every angular sector into one canonical sector.
     * The representative relic sits on the positive X axis.
     */
    vec3 localPosition = vec3(cos(localAngle) *
        radialDistance -
        ringRadius, localY, sin(localAngle) *
        radialDistance);

    /*
     * Individual tilt prevents the rings from reading
     * like perfectly duplicated stamps.
     */
    float tilt = (cellVariation - 0.5) *
        0.45 +
        sin(cellPhase) *
        0.1;

    localPosition.xy = rotate2D(tilt) *
        localPosition.xy;

    /*
     * Each relic gently changes size at a different phase.
     */
    float pulse = sin(cellPhase) *
        0.5 +
        0.5;

    float relicScale = mix(0.52, 0.74, pulse);

    float localMorph = clamp(uMorph * 0.7 +
        pulse * 0.3, 0.0, 1.0);

    float localTwist = uTwist *
        mix(0.6, 1.15, cellVariation);

    float localTime = uTime +
        cellVariation *
        TAU;

    vec4 relicData = mapParametricRelicData(localPosition / relicScale, localMorph, localTwist, localTime);

    relicData.x *= relicScale;

    /*
     * Repeated and central relics intentionally share
     * the same material. Variation only offsets animation.
     */
    relicData.y = MATERIAL_RELIC;
    relicData.w = cellVariation;

    return carveCentralChamber(relicData, p, chamberRadius);
}

/* -------------------------------------------------------------------------- */
/*                              Scene mapping                                 */
/* -------------------------------------------------------------------------- */

vec4 mapSceneData(vec3 p) {
    vec4 centralRelic = mapRelicData(p);
    vec4 repeatedRelics = mapRepeatedRelics(p);

    return unionSceneData(centralRelic, repeatedRelics);
}

float mapScene(vec3 p) {
    return mapSceneData(p).x;
}

/* -------------------------------------------------------------------------- */
/*                             Surface normal                                 */
/* -------------------------------------------------------------------------- */

vec3 calculateNormal(vec3 p) {
    const float offset = 0.0015;

    float distanceX = mapScene(p + vec3(offset, 0.0, 0.0)) -
        mapScene(p - vec3(offset, 0.0, 0.0));

    float distanceY = mapScene(p + vec3(0.0, offset, 0.0)) -
        mapScene(p - vec3(0.0, offset, 0.0));

    float distanceZ = mapScene(p + vec3(0.0, 0.0, offset)) -
        mapScene(p - vec3(0.0, 0.0, offset));

    return normalize(vec3(distanceX, distanceY, distanceZ));
}

/* -------------------------------------------------------------------------- */
/*                                Raymarching                                 */
/* -------------------------------------------------------------------------- */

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

        if(absoluteDistance < SURFACE_EPSILON) {
            return travelledDistance;
        }

        float stepDistance = max(absoluteDistance * STEP_SAFETY, MINIMUM_STEP);

        travelledDistance += stepDistance;

        if(travelledDistance > maximumDistance) {
            break;
        }
    }

    return -1.0;
}

/* -------------------------------------------------------------------------- */
/*                                  Shading                                   */
/* -------------------------------------------------------------------------- */

void main(void) {
    vec3 rayOrigin = uCameraPosition;

    vec3 rayDirection = normalize(vWorldPosition -
        rayOrigin);

    float maximumRayDistance = min(length(vWorldPosition -
        rayOrigin), MAX_DISTANCE);

    float hitDistance = raymarch(rayOrigin, rayDirection, 0.0, maximumRayDistance);

    if(hitDistance < 0.0) {
        discard;
    }

    vec3 hitPosition = rayOrigin +
        rayDirection *
        hitDistance;

    vec4 hitData = mapSceneData(hitPosition);
    float cavityMask = hitData.z;
    float variation = hitData.w;

    vec3 normal = calculateNormal(hitPosition);
    vec3 lightDirection = normalize(vec3(-0.5, 0.8, -0.6));
    vec3 viewDirection = normalize(rayOrigin -
        hitPosition);
    vec3 halfDirection = normalize(lightDirection +
        viewDirection);

    float ambientIntensity = 0.08;
    float diffuseIntensity = 0.9;
    float diffuseFactor = max(dot(normal, lightDirection), 0.0);

    float specularPower = 64.0;
    float specularIntensity = 0.8;
    float specularFactor = pow(max(dot(normal, halfDirection), 0.0), specularPower);

    float fresnelPower = 3.0;
    float fresnelIntensity = 0.7;

    float fresnelFactor = pow(1.0 -
        max(dot(normal, viewDirection), 0.0), fresnelPower);

    vec3 exteriorColor = vec3(0.21, 0.2, 0.19);
    vec3 cavityBaseColor = vec3(0.22, 0.2, 0.2);
    vec3 baseColor = mix(exteriorColor, cavityBaseColor, cavityMask);
    vec3 rimColor = vec3(0.0, 0.75, 1.0);
    vec3 specularColor = vec3(0.5, 0.9, 1.0);
    vec3 cavityGlowColor = vec3(0.0, 1.0, 0.08);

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
        variation * TAU) *
        0.2;

    float cavityEmission = cavityMask *
        (0.65 +
        energyBands *
        0.9) *
        energyPulse;

    color += cavityGlowColor *
        cavityEmission *
        uGlowStrength;

    float fogFactor = 1.0 -
        exp(-hitDistance *
        hitDistance *
        uFogDensity);

    fogFactor = clamp(fogFactor, 0.0, 1.0);

    vec3 fogColor = vec3(0.002, 0.004, 0.014);

    color = mix(color, fogColor, fogFactor);

    gl_FragColor = vec4(color, 1.0);
}
