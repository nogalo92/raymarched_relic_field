import { ShaderMaterial, type Scene } from "@babylonjs/core";

import vertexShader from "./shaders/raymarch.vertex.glsl?raw";
import fragmentShader from "./shaders/raymarch.fragment.glsl?raw";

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
      ],
    },
  );

  material.backFaceCulling = true;

  const startedAt = performance.now();

  material.onBindObservable.add(() => {
    const camera = scene.activeCamera;

    if (!camera) {
      return;
    }

    const elapsedSeconds = (performance.now() - startedAt) / 1000;

    const morph = Math.sin(elapsedSeconds * 0.8) * 0.5 + 0.5;
    const twist = Math.sin(elapsedSeconds * 0.55) * 0.9;

    material.setVector3("uCameraPosition", camera.globalPosition);
    material.setFloat("uMorph", morph);
    material.setFloat("uTwist", twist);
    material.setFloat("uTime", elapsedSeconds);
    material.setFloat("uGlowStrength", 1.0);
  });

  return material;
};
