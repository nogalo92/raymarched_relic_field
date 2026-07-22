precision highp float;

attribute vec3 position;

uniform mat4 world;
uniform mat4 worldViewProjection;

varying vec3 vWorldPosition;

void main(void) {
    vec4 worldPosition = world * vec4(position, 1.0);

    vWorldPosition = worldPosition.xyz;

    gl_Position = worldViewProjection *
        vec4(position, 1.0);
}