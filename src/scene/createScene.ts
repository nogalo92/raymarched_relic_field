import {
  ArcRotateCamera,
  Color4,
  HemisphericLight,
  MeshBuilder,
  Scene,
  Vector3,
  type Engine,
} from "@babylonjs/core";

import { createRaymarchMaterial } from "../raymarch/createRaymarchMaterial";

export const createScene = (
  engine: Engine,
  canvas: HTMLCanvasElement,
): Scene => {
  const scene = new Scene(engine);

  scene.clearColor = new Color4(0.005, 0.01, 0.025, 1);

  const camera = new ArcRotateCamera(
    "MainCamera",
    Math.PI * 0.5,
    Math.PI * 0.48,
    5,
    Vector3.Zero(),
    scene,
  );

  camera.attachControl(canvas, true);

  camera.minZ = 0.01;
  camera.lowerRadiusLimit = 3;
  camera.upperRadiusLimit = 8;

  camera.wheelPrecision = 60;
  camera.pinchPrecision = 80;
  camera.panningSensibility = 0;

  const light = new HemisphericLight(
    "EnvironmentLight",
    new Vector3(0, 1, 0),
    scene,
  );

  light.intensity = 0.6;

  const raymarchBounds = MeshBuilder.CreateBox(
    "RaymarchBounds",
    {
      size: 2,
    },
    scene,
  );

  raymarchBounds.material = createRaymarchMaterial(scene);

  return scene;
};
