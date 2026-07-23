import type { RaymarchSettings } from "../raymarch/raymarch.types";

type NumericSettingKey =
  | "cameraFov"
  | "cavityRadius"
  | "relicScale"
  | "surfaceDisplacement"
  | "glowStrength"
  | "fogDensity";

type ControlConfig = {
  key: NumericSettingKey;
  label: string;
  min: number;
  max: number;
  step: number;
  decimals: number;
};

const controlConfigs: ControlConfig[] = [
  {
    key: "cameraFov",
    label: "Camera FOV",
    min: 0.7,
    max: 3.0,
    step: 0.01,
    decimals: 2,
  },
  {
    key: "cavityRadius",
    label: "Cavity radius",
    min: 0,
    max: 1,
    step: 0.01,
    decimals: 2,
  },
  {
    key: "relicScale",
    label: "Relic scale",
    min: 0.1,
    max: 1,
    step: 0.01,
    decimals: 2,
  },
  {
    key: "surfaceDisplacement",
    label: "Surface displacement",
    min: 0,
    max: 0.18,
    step: 0.001,
    decimals: 3,
  },
  {
    key: "glowStrength",
    label: "Glow strength",
    min: 0,
    max: 3,
    step: 0.01,
    decimals: 2,
  },
  {
    key: "fogDensity",
    label: "Fog density",
    min: 0,
    max: 0.4,
    step: 0.001,
    decimals: 3,
  },
];

export const createControls = (
  container: HTMLElement,
  settings: RaymarchSettings,
): (() => void) => {
  const cleanupCallbacks: Array<() => void> = [];

  container.replaceChildren();
  container.setAttribute("aria-label", "Raymarch controls");

  const header = document.createElement("div");
  header.className = "controls-header";

  const title = document.createElement("h2");
  title.textContent = "Controls";

  const collapseButton = document.createElement("button");
  collapseButton.className = "controls-collapse";
  collapseButton.type = "button";
  collapseButton.setAttribute("aria-expanded", "true");
  collapseButton.textContent = "Hide";
  collapseButton.setAttribute("aria-label", "Hide controls");

  const handleCollapseClick = (): void => {
    const isCollapsed = container.classList.toggle("is-collapsed");

    collapseButton.setAttribute("aria-expanded", String(!isCollapsed));
    collapseButton.textContent = isCollapsed ? "Controls" : "Hide";
    collapseButton.setAttribute(
      "aria-label",
      isCollapsed ? "Show controls" : "Hide controls",
    );
  };

  collapseButton.addEventListener("click", handleCollapseClick);
  cleanupCallbacks.push(() => {
    collapseButton.removeEventListener("click", handleCollapseClick);
  });

  header.append(title, collapseButton);
  container.append(header);

  const body = document.createElement("div");
  body.className = "controls-body";
  container.append(body);

  controlConfigs.forEach((config) => {
    const field = document.createElement("label");
    field.className = "control-field";

    const header = document.createElement("span");
    header.className = "control-header";

    const name = document.createElement("span");
    name.textContent = config.label;

    const value = document.createElement("output");
    value.value = settings[config.key].toFixed(config.decimals);

    const input = document.createElement("input");
    input.type = "range";
    input.min = config.min.toString();
    input.max = config.max.toString();
    input.step = config.step.toString();
    input.value = settings[config.key].toString();

    const handleInput = (): void => {
      settings[config.key] = input.valueAsNumber;
      value.value = input.valueAsNumber.toFixed(config.decimals);
    };

    input.addEventListener("input", handleInput);
    cleanupCallbacks.push(() => {
      input.removeEventListener("input", handleInput);
    });

    header.append(name, value);
    field.append(header, input);
    body.append(field);
  });

  return () => {
    cleanupCallbacks.forEach((cleanup) => {
      cleanup();
    });

    container.replaceChildren();
  };
};
