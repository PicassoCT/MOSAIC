-- Only the surviving body of a vehiclecorpse is heated. The glass and
-- shards have already exploded and gl.UnitPiece ignores piece visibility.
return function()
    if not (gl.CreateShader and gl.UnitPiece and gl.UnitPieceMultMatrix and gl.UnitMultMatrix) then
        return nil, 'missing unit piece rendering'
    end
    local source = VFS.LoadFile('luaui/widgets_mosaic/shaders/wreck_molten.frag')
    if not source then return nil, 'missing wreck heat source' end
    local shader = gl.CreateShader({
        vertex = [[#version 150 compatibility
            out vec3 body;
            out vec2 uv;
            void main() {
                body = gl_Vertex.xyz;
                uv = gl_MultiTexCoord0.xy;
                gl_Position = gl_ModelViewProjectionMatrix * gl_Vertex;
            }
        ]],
        fragment = source, uniformInt = {finishTex=0},
    })
    if not shader then return nil, gl.GetShaderLog() end
    local burn = gl.GetUniformLocation(shader, 'burn')
    local glUniform, glPushMatrix, glPopMatrix = gl.Uniform, gl.PushMatrix, gl.PopMatrix
    local glUnitMultMatrix, glUnitPieceMultMatrix, glUnitPiece = gl.UnitMultMatrix, gl.UnitPieceMultMatrix, gl.UnitPiece
    local body, texture
    local self = {}
    function self:Draw(flames, first)
        -- Every admitted car uses the same model, material and piece index.
        if not body then
            local id = flames[first].wreckID
            local pieces = Spring.GetUnitPieceMap(id)
            local defID = Spring.GetUnitDefID(id)
            if not (pieces and pieces.center and defID) then return end
            body, texture = pieces.center, '%' .. defID .. ':0'
        end
        gl.PushAttrib(GL.ALL_ATTRIB_BITS)
        gl.DepthTest(GL.LEQUAL)
        gl.DepthMask(false)
        gl.PolygonOffset(-0.25, -1)
        gl.Culling(false)
        gl.AlphaTest(false)
        gl.Blending(GL.ONE, GL.ONE)
        if gl.Texture(0, texture) then
            gl.UseShader(shader)
            for i=first,#flames do
                local flame = flames[i]
                local id = flame.wreckID
                if id then
                    glUniform(burn, flame.burnAge, flame.opacity, id % 37)
                    glPushMatrix()
                    glUnitMultMatrix(id)
                    glUnitPieceMultMatrix(id, body)
                    glUnitPiece(id, body)
                    glPopMatrix()
                end
            end
            gl.UseShader(0)
            gl.Texture(0, false)
        end
        gl.PopAttrib()
    end
    function self:Shutdown()
        if shader then gl.DeleteShader(shader); shader=nil end
    end
    return self
end
