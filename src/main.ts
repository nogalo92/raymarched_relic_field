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
const infoToggle = document.querySelector<HTMLButtonElement>("#infoToggle");
const infoClose = document.querySelector<HTMLButtonElement>("#infoClose");
const infoDialog = document.querySelector<HTMLElement>("#infoDialog");

if (!canvas) {
  throw new Error("Could not find the #renderCanvas element.");
}

if (!controls) {
  throw new Error("Could not find the #controls element.");
}

if (!loadingScreen) {
  throw new Error("Could not find the #loadingScreen element.");
}

if (!infoToggle) {
  throw new Error("Could not find the #infoToggle element.");
}

if (!infoClose) {
  throw new Error("Could not find the #infoClose element.");
}

if (!infoDialog) {
  throw new Error("Could not find the #infoDialog element.");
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

const openInfoDialog = (): void => {
  infoDialog.hidden = false;
  infoDialog.classList.add("is-open");
  infoToggle.setAttribute("aria-expanded", "true");
  infoClose.focus();
};

const closeInfoDialog = (): void => {
  infoDialog.classList.remove("is-open");
  infoDialog.hidden = true;
  infoToggle.setAttribute("aria-expanded", "false");
  infoToggle.focus();
};

const handleInfoDialogClick = (event: MouseEvent): void => {
  if (event.target === infoDialog) {
    closeInfoDialog();
  }
};

const handleDocumentKeyDown = (event: KeyboardEvent): void => {
  if (event.key === "Escape" && !infoDialog.hidden) {
    closeInfoDialog();
  }
};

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
infoToggle.addEventListener("click", openInfoDialog);
infoClose.addEventListener("click", closeInfoDialog);
infoDialog.addEventListener("click", handleInfoDialogClick);
document.addEventListener("keydown", handleDocumentKeyDown);

window.addEventListener("beforeunload", () => {
  window.removeEventListener("resize", handleResize);
  infoToggle.removeEventListener("click", openInfoDialog);
  infoClose.removeEventListener("click", closeInfoDialog);
  infoDialog.removeEventListener("click", handleInfoDialogClick);
  document.removeEventListener("keydown", handleDocumentKeyDown);
  loadingScreen.removeEventListener(
    "transitionend",
    handleLoadingTransitionEnd,
  );

  disposeControls();
  scene.dispose();
  engine.dispose();
});
