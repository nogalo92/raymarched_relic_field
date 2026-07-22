import {
  ArcRotateCamera,
  Color4,
  HemisphericLight,
  MeshBuilder,
  Scene,
  Vector3,
  type Engine,
} from "@babylonjs/core";

import {
  createRaymarchMaterial,
  RaymarchSceneMode,
  RaymarchSceneModeLabel,
  raymarchSettings,
} from "../raymarch/createRaymarchMaterial";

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
    3.2,
    Vector3.Zero(),
    scene,
  );

  camera.attachControl(canvas, true);

  camera.minZ = 0.01;
  camera.lowerRadiusLimit = 2.6;
  camera.upperRadiusLimit = 3.5;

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
      size: 30,
    },
    scene,
  );

  raymarchBounds.material = createRaymarchMaterial(scene);
  raymarchBounds.isPickable = false;

  const handleModeKey = (event: KeyboardEvent): void => {
    const mode = Number(event.key);

    if (
      Number.isInteger(mode) &&
      mode >= RaymarchSceneMode.Relic &&
      mode <= RaymarchSceneMode.FoldedFractal
    ) {
      raymarchSettings.sceneMode = mode as RaymarchSceneMode;

      console.log(
        "Raymarch mode:",
        RaymarchSceneModeLabel[raymarchSettings.sceneMode],
      );
    }
  };

  window.addEventListener("keydown", handleModeKey);

  return scene;
};
