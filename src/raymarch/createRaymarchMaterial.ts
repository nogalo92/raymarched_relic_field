import { ShaderMaterial, type Scene } from "@babylonjs/core";

import vertexShader from "./shaders/raymarch.vertex.glsl?raw";
import fragmentShader from "./shaders/raymarch.fragment.glsl?raw";
import type { RaymarchSettings } from "./raymarch.types";

export const raymarchSettings: RaymarchSettings = {
  morph: 0,
  twist: 0,
  cameraFov: 1.4,
  cavityRadius: 0.7,
  relicScale: 0.4,
  glowStrength: 1.0,
  surfaceDisplacement: 0.085,
  fogDensity: 0.05,
};

export const createRaymarchMaterial = (scene: Scene): ShaderMaterial => {
  const material = new ShaderMaterial(
    "RaymarchMaterial",
    scene,
    {
      vertexSource: vertexShader,
      fragmentSource: fragmentShader,
      spectorName: "RaymarchRelic",
    },
    {
      attributes: ["position"],
      uniforms: [
        "world",
        "worldViewProjection",
        "uCameraPosition",
        "uMorph",
        "uTwist",
        "uTime",
        "uCavityRadius",
        "uRelicScale",
        "uGlowStrength",
        "uSurfaceDisplacement",
        "uFogDensity",
      ],
    },
  );

  material.backFaceCulling = false;

  const startedAt = performance.now();

  material.onBindObservable.add(() => {
    const camera = scene.activeCamera;

    if (!camera) {
      return;
    }

    const elapsedSeconds = (performance.now() - startedAt) / 1000;
    const animatedMorph = Math.sin(elapsedSeconds * 0.8) * 0.5 + 0.5;
    const animatedTwist = Math.sin(elapsedSeconds * 0.47) * 1.2;

    material.setVector3("uCameraPosition", camera.globalPosition);
    material.setFloat("uTime", elapsedSeconds);
    material.setFloat("uMorph", animatedMorph);
    material.setFloat("uTwist", animatedTwist);
    material.setFloat("uCavityRadius", raymarchSettings.cavityRadius);
    material.setFloat("uRelicScale", raymarchSettings.relicScale);
    material.setFloat("uGlowStrength", raymarchSettings.glowStrength);
    material.setFloat(
      "uSurfaceDisplacement",
      raymarchSettings.surfaceDisplacement,
    );
    material.setFloat("uFogDensity", raymarchSettings.fogDensity);
  });

  return material;
};
