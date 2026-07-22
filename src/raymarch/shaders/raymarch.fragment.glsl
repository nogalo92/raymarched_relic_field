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

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

const float MATERIAL_RELIC = 1.0;
const float MATERIAL_REPEATED_RELIC = 2.0;
const float MATERIAL_LINK = 3.0;

const float CAMERA_RAY_OFFSET = 0.02;

/* -------------------------------------------------------------------------- */
/*                                  Utilities                                 */
/* -------------------------------------------------------------------------- */

mat2 rotate2D(float angle) {
    float sine = sin(angle);
    float cosine = cos(angle);

    return mat2(cosine, -sine, sine, cosine);
}

float hash31(vec3 p) {
    return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) *
        43758.5453123);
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

    return length(q) -
        minorRadius;
}

float sdCapsule(
    vec3 p,
    vec3 pointA,
    vec3 pointB,
    float radius
) {
    vec3 pointOffset = p - pointA;

    vec3 segment = pointB - pointA;

    float segmentLengthSquared = max(dot(segment, segment), 0.0001);

    float segmentPosition = clamp(dot(pointOffset, segment) /
        segmentLengthSquared, 0.0, 1.0);

    return length(pointOffset -
        segment *
        segmentPosition) - radius;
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
        (cutterDistance +
        baseDistance) /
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

    if(chamberBoundary >
        environmentData.x) {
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

    float cavityDistance = sdSphere(p, 0.75);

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
/*                         Finite radial relic ring                            */
/* -------------------------------------------------------------------------- */

vec4 mapRelicRing(
    vec3 p,
    float ringIndex,
    float sectorCount,
    float verticalSpacing,
    float baseRingRadius,
    float minimumRelicScale,
    float maximumRelicScale,
    float maximumRow,
    float ringAngularOffset,
    float rowAngularMultiplier,
    float phaseOffset,
    float linkRadiusMultiplier
) {
    float rowId = floor((p.y +
        verticalSpacing *
        0.5) /
        verticalSpacing);

    float localY = mod(p.y +
        verticalSpacing *
        0.5, verticalSpacing) -
        verticalSpacing *
        0.5;

    float radialDistance = length(p.xz);

    float worldAngle = atan(p.z, p.x);

    float sectorAngle = TAU /
        sectorCount;

    float rowAngularOffset = rowId *
        sectorAngle *
        rowAngularMultiplier;

    float shiftedAngle = worldAngle -
        rowAngularOffset -
        ringAngularOffset;

    float sectorId = floor((shiftedAngle +
        sectorAngle *
        0.5) /
        sectorAngle);

    float localAngle = mod(shiftedAngle +
        sectorAngle *
        0.5, sectorAngle) -
        sectorAngle *
        0.5;

    vec3 cellId = vec3(sectorId, rowId, ringIndex);

    float cellVariation = hash31(cellId);

    float cellPhase = uTime * 0.65 +
        sectorId * 0.72 +
        rowId * 1.13 +
        phaseOffset;

    float resonanceWave = sin(uTime * 2.0 -
        rowId * 0.8 -
        sectorId * 0.42 +
        phaseOffset) *
        0.5 +
        0.5;

    float activation = smoothstep(0.68, 1.0, resonanceWave);

    float quietRadialMotion = sin(cellPhase * 0.45) *
        0.08;

    float ringRadius = baseRingRadius +
        quietRadialMotion -
        activation * 0.38;

    vec3 localPosition = vec3(cos(localAngle) *
        radialDistance -
        ringRadius, localY, sin(localAngle) *
        radialDistance);

    localPosition.xz = rotate2D(-PI * 0.5) *
        localPosition.xz;

    float inwardLean = -0.2 -
        activation * 0.12;

    float individualTilt = (cellVariation -
        0.5) *
        0.12 +
        sin(cellPhase) *
        0.04;

    localPosition.xy = rotate2D(inwardLean +
        individualTilt) *
        localPosition.xy;

    float relicScale = mix(minimumRelicScale, maximumRelicScale, activation);

    float localMorph = mix(uMorph * 0.6, 1.0, activation);

    float localTwist = uTwist +
        activation * 1.4;

    float localTime = uTime +
        cellVariation *
        TAU +
        phaseOffset;

    vec4 relicData = mapParametricRelicData(localPosition /
        relicScale, localMorph, localTwist, localTime);

    relicData.x *= relicScale;

    relicData.y = MATERIAL_REPEATED_RELIC;

    relicData.w = activation;

    float fieldHalfHeight = (maximumRow +
        0.5) *
        verticalSpacing;

    float verticalClipDistance = abs(p.y) -
        fieldHalfHeight;

    relicData.x = max(relicData.x, verticalClipDistance);

    float cellCenterAngle = sectorId *
        sectorAngle +
        rowAngularOffset +
        ringAngularOffset;

    vec3 radialDirection = vec3(cos(cellCenterAngle), 0.0, sin(cellCenterAngle));

    vec3 tangentDirection = vec3(-radialDirection.z, 0.0, radialDirection.x);

    float rowCenterY = rowId *
        verticalSpacing;

    vec3 cellCenter = radialDirection *
        ringRadius +
        vec3(0.0, rowCenterY, 0.0);

    vec3 linkStart = radialDirection *
        0.95 +
        vec3(0.0, clamp(rowCenterY * 0.12, -0.5, 0.5), 0.0);

    vec3 linkEnd = cellCenter -
        radialDirection *
        (relicScale *
        0.72);

    vec3 linkMidpoint = mix(linkStart, linkEnd, 0.5);

    linkMidpoint += tangentDirection *
        (sin(cellPhase * 0.45 +
        ringIndex) *
        0.32);

    linkMidpoint.y += 0.3 +
        abs(rowId) *
        0.1;

    float linkStrength = smoothstep(0.35, 1.0, activation);

    float linkRadius = (0.007 +
        linkStrength *
        0.032) *
        linkRadiusMultiplier;

    float linkDistanceA = sdCapsule(p, linkStart, linkMidpoint, linkRadius);

    float linkDistanceB = sdCapsule(p, linkMidpoint, linkEnd, linkRadius);

    float linkDistance = min(linkDistanceA, linkDistanceB);

    linkDistance += (1.0 -
        linkStrength) *
        0.1;

    linkDistance = max(linkDistance, verticalClipDistance);

    vec4 linkData = createSceneData(linkDistance, MATERIAL_LINK, 0.0, activation);

    vec4 ringData = unionSceneData(relicData, linkData);

    return carveCentralChamber(ringData, p, 1.05);
}

/* -------------------------------------------------------------------------- */
/*                              Scene mapping                                 */
/* -------------------------------------------------------------------------- */

vec4 mapSceneData(vec3 p) {
    vec4 centralRelic = mapRelicData(p);

    vec4 innerRing = mapRelicRing(p, 0.0, 12.0, 1.45, 5.2, 0.46, 0.68, 3.0, 0.0, 0.38, 0.0, 1.0);

    vec4 outerRing = mapRelicRing(p, 1.0, 18.0, 1.75, 7.4, 0.30, 0.48, 2.0, TAU / 36.0, -0.26, 1.7, 0.58);

    vec4 repeatedField = unionSceneData(innerRing, outerRing);

    return unionSceneData(centralRelic, repeatedField);
}

float mapScene(vec3 p) {
    return mapSceneData(p).x;
}

/* -------------------------------------------------------------------------- */
/*                             Surface normal                                 */
/* -------------------------------------------------------------------------- */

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

/* -------------------------------------------------------------------------- */
/*                                  Shading                                   */
/* -------------------------------------------------------------------------- */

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

    vec3 lightDirection = normalize(vec3(-0.5, 0.8, -0.6));

    vec3 viewDirection = -rayDirection;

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

    vec3 emissionColor = vec3(0.0, 1.0, 0.08);

    float emissionStrength = 0.0;

    if(materialId >
        2.5) {
        baseColor = vec3(0.0, 0.035, 0.045);

        rimColor = vec3(0.0, 0.9, 1.0);

        specularColor = vec3(0.3, 0.95, 1.0);

        specularPower = 24.0;

        specularIntensity = 0.35;

        fresnelIntensity = 0.35;

        emissionColor = vec3(0.0, 0.8, 1.0);

        emissionStrength = 0.45 +
            variation *
            1.25;
    }

    specularFactor = pow(max(dot(normal, halfDirection), 0.0), specularPower);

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
        float relicActivation = materialId <
            1.5 ? 1.0 : variation;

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

    float fogFactor = 1.0 -
        exp(-hitDistance *
        hitDistance *
        uFogDensity);

    fogFactor = clamp(fogFactor, 0.0, 1.0);

    vec3 fogColor = vec3(0.002, 0.004, 0.014);

    color = mix(color, fogColor, fogFactor);

    gl_FragColor = vec4(color, 1.0);
}
