#version 150 compatibility
// Adapted from PicassoCT's Journeywar jw_HeatDeathShader.lua.
uniform vec3 burn;
out vec3 body;
out vec2 uv;
out vec3 fNormal;

void main()
{
    body = gl_Vertex.xyz;
    uv = gl_MultiTexCoord0.xy;
    fNormal = normalize(gl_NormalMatrix * gl_Normal);

    // HeatDeath's inverse-cosine melt. This DAE has local Z up. Deform in
    // model space so moving the camera cannot change which way steel sags.
    vec3 n = normalize(gl_Normal);
    float molten = 1.0 - cos(burn.x * 1.57079633);
    float percentage = sqrt(abs(n.z) / (abs(n.x) + abs(n.y) + 0.01)) / 50.0;
    float signum = n.z >= 0.0 ? -1.41 : 1.0;
    float changeRate = percentage * signum * molten * min(2.0 * burn.x, 1.0);

    // Only the luminous skin moves. Test against the original body depth,
    // otherwise the inward-moving hot roof disappears into the opaque wreck.
    vec4 surface = gl_ModelViewProjectionMatrix * gl_Vertex;
    vec4 melted = surface + gl_ModelViewProjectionMatrix * vec4(n * changeRate, 0.0);
    gl_Position = vec4(melted.xy, surface.zw);
}
