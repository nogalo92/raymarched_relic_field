precision highp float;

uniform vec3 uCameraPosition;

uniform float uMorph;
uniform float uTwist;
uniform float uTime;
uniform float uGlowStrength;
uniform float uSurfaceDisplacement;
uniform float uFogDensity;

uniform int uSceneMode;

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
const float MATERIAL_FRACTAL = 3.0;

/* -------------------------------------------------------------------------- */
/*                                  Utilities                                 */
/* -------------------------------------------------------------------------- */

mat2 rotate2D(float angle) {
    float sine = sin(angle);
    float cosine = cos(angle);

    return mat2(cosine, -sine, sine, cosine);
}

vec3 repeat3D(
    vec3 p,
    float cellSize
) {
    return mod(p + cellSize * 0.5, cellSize) - cellSize * 0.5;
}

vec3 getCellId(
    vec3 p,
    float cellSize
) {
    return floor((p + cellSize * 0.5) /
        cellSize);
}

float hash31(vec3 p) {
    return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) *
        43758.5453123);
}

vec3 proceduralPalette(float value) {
    return 0.5 +
        0.5 *
        cos(TAU *
        (vec3(value) +
        vec3(0.0, 0.33, 0.67)));
}

/**
 * Scene data:
 *
 * x = signed distance
 * y = material ID
 * z = cavity/glow mask
 * w = procedural variation
 */
vec4 createSceneData(
    float distance,
    float materialId,
    float cavityMask,
    float variation
) {
    return vec4(distance, materialId, cavityMask, variation);
}

/**
 * Standard union between two scene records.
 *
 * The record with the smaller distance controls
 * both the geometry and material information.
 */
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

/**
 * Returns:
 *
 * x = carved distance
 * y = cutter/cavity mask
 */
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

/**
 * Removes a spherical area around the origin from
 * an environment, creating an empty central chamber.
 */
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

vec4 mapRelicData(vec3 p) {
    vec3 q = twistY(p, uTwist);

    float sphereDistance = sdSphere(q, 0.75);

    float boxDistance = sdRoundBox(q, vec3(0.7), 0.18);

    float bodyDistance = mix(sphereDistance, boxDistance, uMorph);

    vec3 torusPosition = q -
        vec3(0.0, 0.12, 0.0);

    torusPosition.yz = rotate2D(0.45) *
        torusPosition.yz;

    float torusDistance = sdTorus(torusPosition, vec2(0.62, 0.16));

    float relicDistance = smoothUnion(bodyDistance, torusDistance, 0.18);

    vec3 cavityPosition = p -
        vec3(0.0, 0.0, 0.0);

    float cavityDistance = sdSphere(cavityPosition, 0.7);

    vec2 carvedRelic = smoothSubtractionData(relicDistance, cavityDistance, 0.08);

    float surfacePattern = getSurfacePatternXYZWave(q, uTime);

    float finalDistance = carvedRelic.x +
        surfacePattern *
        uSurfaceDisplacement;

    float variation = surfacePattern *
        0.5 +
        0.5;

    return createSceneData(finalDistance, MATERIAL_RELIC, carvedRelic.y, variation);
}

/* -------------------------------------------------------------------------- */
/*                            Repeated relic space                            */
/* -------------------------------------------------------------------------- */

vec4 mapRepeatedRelics(vec3 p) {
    const float cellSize = 3.2;
    const float relicScale = 0.72;

    vec3 cellId = getCellId(p, cellSize);

    vec3 localPosition = repeat3D(p, cellSize);

    float cellVariation = hash31(cellId);

    localPosition.xz = rotate2D(cellVariation *
        TAU +
        uTime * 0.04) *
        localPosition.xz;

    /*
     * To scale an SDF shape:
     *
     * evaluate at p / scale
     * multiply returned distance by scale
     */
    vec4 relicData = mapRelicData(localPosition /
        relicScale);

    relicData.x *= relicScale;

    relicData.y = MATERIAL_REPEATED_RELIC;

    relicData.w = cellVariation;

    return carveCentralChamber(relicData, p, 3.8);
}

/* -------------------------------------------------------------------------- */
/*                         Recursive folded structure                         */
/* -------------------------------------------------------------------------- */

/**
 * Returns:
 *
 * x = distance
 * y = orbit-trap-like value
 */
vec2 sdFractalStructureData(
    vec3 p,
    float time
) {
    /*
     * A slightly denser repetition and thicker primitive
     * make the folded structure easier for sphere tracing
     * to hit reliably.
     */
    vec3 q = repeat3D(p, 4.5);

    float minimumDistance = 1000.0;
    float minimumTrap = 1000.0;
    float accumulatedScale = 1.0;

    for(int i = 0; i < 5; i++) {
        q = abs(q);

        q.xy = rotate2D(0.65 +
            time * 0.025) *
            q.xy;

        q.xz = rotate2D(0.45 +
            float(i) * 0.08) *
            q.xz;

        q -= vec3(0.65, 0.55, 0.6);

        /*
         * Divide by the accumulated scale so the trap
         * remains comparable across recursive levels.
         */
        minimumTrap = min(minimumTrap, length(q) / accumulatedScale);

        float shapeDistance = sdRoundBox(q, vec3(0.25), 0.065) / accumulatedScale;

        minimumDistance = min(minimumDistance, shapeDistance);

        q *= 1.65;
        accumulatedScale *= 1.65;
    }

    return vec2(minimumDistance, minimumTrap);
}

vec4 mapFractalEnvironment(vec3 p) {
    vec2 fractalData = sdFractalStructureData(p, uTime);

    /*
     * The previous exponential mapping often reduced
     * variation almost to zero, which made this mode black.
     * This reciprocal falloff preserves a useful range.
     */
    float variation = 1.0 /
        (1.0 + fractalData.y * 1.5);

    variation = smoothstep(0.05, 0.8, variation);

    vec4 data = createSceneData(fractalData.x, MATERIAL_FRACTAL, 0.0, variation);

    return carveCentralChamber(data, p, 3.8);
}

/* -------------------------------------------------------------------------- */
/*                              Scene selection                               */
/* -------------------------------------------------------------------------- */

vec4 mapEnvironmentData(vec3 p) {
    if(uSceneMode == 1) {
        return mapRepeatedRelics(p);
    }

    if(uSceneMode == 2) {
        return mapFractalEnvironment(p);
    }

    return createSceneData(MAX_DISTANCE, 0.0, 0.0, 0.0);
}

vec4 mapSceneData(vec3 p) {
    vec4 centralRelic = mapRelicData(p);

    if(uSceneMode == 0) {
        return centralRelic;
    }

    vec4 environment = mapEnvironmentData(p);

    return unionSceneData(centralRelic, environment);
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

        /*
         * Folded mode uses an approximate distance field
         * with thinner recursive details, so it needs a
         * more conservative step.
         */
        float stepSafety = STEP_SAFETY;

        if(uSceneMode == 2) {
            stepSafety = 0.2;
        }

        float stepDistance = max(absoluteDistance *
            stepSafety, MINIMUM_STEP);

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

    float hitDistance = raymarch(rayOrigin, rayDirection, 0.0, maximumRayDistance);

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

    vec3 baseColor = vec3(0.21, 0.2, 0.19);

    vec3 rimColor = vec3(0.0, 0.75, 1.0);

    vec3 specularColor = vec3(0.5, 0.9, 1.0);

    vec3 emissionColor = vec3(0.0);

    float emissionStrength = 0.0;

    /*
     * Central relic.
     */
    if(materialId <
        1.5) {
        vec3 exteriorColor = vec3(0.21, 0.2, 0.19);

        vec3 cavityBaseColor = vec3(0.22, 0.2, 0.2);

        baseColor = mix(exteriorColor, cavityBaseColor, cavityMask);

        rimColor = vec3(0.0, 0.75, 1.0);

        emissionColor = vec3(0.0, 1.0, 0.08);
    }
    /*
     * Repeated versions of the relic.
     */
    else if(materialId <
        2.5) {
        vec3 exteriorColor = mix(vec3(0.025, 0.01, 0.08), vec3(0.18, 0.025, 0.28), variation);

        vec3 cavityColor = vec3(0.55, 0.03, 0.8);

        baseColor = mix(exteriorColor, cavityColor, cavityMask);

        rimColor = vec3(0.75, 0.1, 1.0);

        specularColor = vec3(1.0, 0.45, 1.0);

        emissionColor = vec3(0.75, 0.05, 1.0);
    }
    /*
     * Recursive folded structure.
     */
    else {
        vec3 paletteColor = proceduralPalette(variation * 0.7 +
            uTime * 0.012 +
            0.08);

        /*
         * Keep a visible minimum base and emission so low
         * orbit values never collapse the result to black.
         */
        baseColor = mix(vec3(0.06, 0.012, 0.09), paletteColor * 0.55, 0.35 + variation * 0.5);

        rimColor = vec3(1.0, 0.18, 0.04);

        specularColor = vec3(1.0, 0.65, 0.25);

        emissionColor = paletteColor;

        emissionStrength = 0.08 +
            variation * 0.5;
    }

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

    /*
     * Relic cavity energy.
     */
    if(materialId <
        2.5) {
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

        color += emissionColor *
            cavityEmission *
            uGlowStrength;
    }

    /*
     * Environment emission.
     */
    color += emissionColor *
        emissionStrength *
        uGlowStrength;

    /*
     * Distance fog is only needed for the
     * infinite-space modes.
     */
    if(uSceneMode > 0) {
        /*
         * Folded geometry is more sparse and often farther
         * from the camera, so use slightly weaker fog.
         */
        float modeFogMultiplier = 1.0;

        if(uSceneMode == 2) {
            modeFogMultiplier = 0.55;
        }

        float fogFactor = 1.0 -
            exp(-hitDistance *
            hitDistance *
            uFogDensity *
            modeFogMultiplier);

        fogFactor = clamp(fogFactor, 0.0, 1.0);

        vec3 fogColor = vec3(0.002, 0.004, 0.014);

        color = mix(color, fogColor, fogFactor);
    }

    gl_FragColor = vec4(color, 1.0);
}
