#version 150 compatibility
out vec2 faceUV;
out float localHeight;
out vec3 localPosition;
void main() {
    faceUV = gl_MultiTexCoord0.xy;
    localHeight = gl_Vertex.y;
    localPosition = gl_Vertex.xyz;
    gl_Position = gl_ModelViewProjectionMatrix * gl_Vertex;
}
