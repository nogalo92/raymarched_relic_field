import { Engine } from "@babylonjs/core/Engines/engine";

import "./styles.css";
import { createScene } from "./scene/createScene";

const canvas = document.querySelector<HTMLCanvasElement>("#renderCanvas");

if (!canvas) {
  throw new Error("Could not find the #renderCanvas element.");
}

const engine = new Engine(
  canvas,
  true,
  {
    preserveDrawingBuffer: false,
    stencil: true,
  },
  true,
);

const scene = createScene(engine, canvas);

engine.runRenderLoop(() => {
  scene.render();
});

const handleResize = (): void => {
  engine.resize();
};

window.addEventListener("resize", handleResize);

window.addEventListener("beforeunload", () => {
  window.removeEventListener("resize", handleResize);

  scene.dispose();
  engine.dispose();
});
