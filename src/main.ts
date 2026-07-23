import { Engine } from "@babylonjs/core/Engines/engine";

import "./styles.css";
import { createScene } from "./scene/createScene";
import { raymarchSettings } from "./raymarch/createRaymarchMaterial";
import { createControls } from "./ui/createControls";
import {
  bindInfoPanel,
  hideLoadingScreen,
  setLoadingStatus,
} from "./ui/infoPanel";

const canvas = document.querySelector<HTMLCanvasElement>("#renderCanvas");
const controls = document.querySelector<HTMLElement>("#controls");
const loadingScreen = document.querySelector<HTMLElement>("#loadingScreen");

if (!canvas) {
  throw new Error("Could not find the #renderCanvas element.");
}

if (!controls) {
  throw new Error("Could not find the #controls element.");
}

if (!loadingScreen) {
  throw new Error("Could not find the #loadingScreen element.");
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
const disposeControls = createControls(controls, raymarchSettings);

bindInfoPanel();
setLoadingStatus("Compiling relic field");

const handleLoadingTransitionEnd = (): void => {
  loadingScreen.hidden = true;
};

scene.executeWhenReady(() => {
  setLoadingStatus("Relic field online");
  hideLoadingScreen();
  loadingScreen.addEventListener("transitionend", handleLoadingTransitionEnd, {
    once: true,
  });
});

engine.runRenderLoop(() => {
  scene.render();
});

const handleResize = (): void => {
  engine.resize();
};

window.addEventListener("resize", handleResize);

window.addEventListener("beforeunload", () => {
  window.removeEventListener("resize", handleResize);
  loadingScreen.removeEventListener("transitionend", handleLoadingTransitionEnd);

  disposeControls();
  scene.dispose();
  engine.dispose();
});
