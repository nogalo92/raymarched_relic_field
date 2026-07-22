import { ShaderMaterial, type Scene } from "@babylonjs/core";

import vertexShader from "./shaders/raymarch.vertex.glsl?raw";
import fragmentShader from "./shaders/raymarch.fragment.glsl?raw";

export const RaymarchSceneMode = {
  Relic: 0,
  RepeatedRelics: 1,
  FoldedFractal: 2,
} as const;

export type RaymarchSceneMode =
  (typeof RaymarchSceneMode)[keyof typeof RaymarchSceneMode];

export const RaymarchSceneModeLabel: Record<RaymarchSceneMode, string> = {
  [RaymarchSceneMode.Relic]: "Relic",
  [RaymarchSceneMode.RepeatedRelics]: "Repeated Relics",
  [RaymarchSceneMode.FoldedFractal]: "Folded Fractal",
};

export type RaymarchSettings = {
  sceneMode: RaymarchSceneMode;
  morph: number;
  twist: number;
  glowStrength: number;
  surfaceDisplacement: number;
  fogDensity: number;
};

export const raymarchSettings: RaymarchSettings = {
  sceneMode: RaymarchSceneMode.Relic,
  morph: 0,
  twist: 0,
  glowStrength: 1,
  surfaceDisplacement: 0.025,
  fogDensity: 0.018,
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
        "uGlowStrength",
        "uSurfaceDisplacement",
        "uFogDensity",
        "uSceneMode",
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
    material.setFloat("uGlowStrength", raymarchSettings.glowStrength);
    material.setFloat(
      "uSurfaceDisplacement",
      raymarchSettings.surfaceDisplacement,
    );
    material.setFloat("uFogDensity", raymarchSettings.fogDensity);
    material.setInt("uSceneMode", raymarchSettings.sceneMode);
  });

  return material;
};
