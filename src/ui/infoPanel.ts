const shaderInfoLines = [
  "Raymarched Relic Vortex",
  "",
  "Concepts:",
  "- Fragment shader raymarches a signed distance field inside a Babylon.js box",
  "- Central relic morphs between sphere and rounded box SDFs",
  "- A torus is smoothly merged into the body and a sphere carves the internal cavity",
  "- Repeated relics are placed procedurally using angular sector and depth cell IDs",
  "- Depth layers rotate into a spiral vortex and scroll to simulate forward travel",
  "- Stable cell hashing controls palette, spin, wobble, morph, twist, and animation phase",
  "- Numerical SDF normals drive custom diffuse, Blinn-Phong specular, and Fresnel rim lighting",
  "",
  "Core formulas:",
  "bodyDistance = mix(sphereDistance, boxDistance, morph)",
  "relicDistance = smoothUnion(bodyDistance, torusDistance, blend)",
  "cavity = smoothSubtraction(relicDistance, sphereCavity)",
  "cellId = vec3(sectorId, depthId, 0.0)",
  "cellVariation = hash31(cellId)",
  "paletteIndex = floor(cellVariation * paletteCount)",
  "spiralOffset = mod(depthId * spiralStrength, TAU)",
  "travelDepth = position.z - time * flySpeed",
  "specular = pow(max(dot(normal, halfDirection), 0.0), specularPower)",
  "rim = pow(1.0 - max(dot(normal, viewDirection), 0.0), fresnelPower)",
  "fog = 1.0 - exp(-hitDistance * hitDistance * fogDensity)",
  "",
].join("\n");

export const bindInfoPanel = (): void => {
  const shaderInfoBlocks =
    document.querySelectorAll<HTMLElement>("#shaderInfo, #mobileShaderInfo");

  shaderInfoBlocks.forEach((shaderInfo) => {
    shaderInfo.textContent = shaderInfoLines;
  });
};

export const setLoadingStatus = (message: string): void => {
  const loadingStatus = document.querySelector<HTMLElement>("#loadingStatus");

  if (loadingStatus) {
    loadingStatus.textContent = message;
  }
};

export const hideLoadingScreen = (): void => {
  const loadingScreen = document.querySelector<HTMLElement>("#loadingScreen");

  if (!loadingScreen) {
    return;
  }

  loadingScreen.classList.add("is-hidden");
  loadingScreen.setAttribute("aria-hidden", "true");
};
