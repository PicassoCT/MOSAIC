#version 150 compatibility
uniform mat4 unitView;
uniform mat4 viewInverse;
out vec3 localPos;
out vec3 worldNormal;
out vec2 uv;

void main() {
    vec4 eye = gl_ModelViewMatrix * gl_Vertex;
    // Remove the platform's translation and rotation, retaining animated pieces.
    localPos = transpose(mat3(unitView)) * (eye.xyz - unitView[3].xyz);
    worldNormal = mat3(viewInverse) * gl_NormalMatrix * gl_Normal;
    uv = gl_MultiTexCoord0.st;
    gl_Position = gl_ProjectionMatrix * eye;
}
