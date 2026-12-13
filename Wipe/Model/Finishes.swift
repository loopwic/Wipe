import SceneKit

/// SceneKit passes the mesh coordinates to Metal so the satin grain and
/// contact shadows stay attached to the parts as the viewing angle changes.
enum Finishes {
    static func aluminum(trackpad: Bool = false) -> SCNMaterial {
        let material = MacBook.material(trackpad ? 0x37383e : 0x3f4146, specular: trackpad ? 0.09 : 0.13)
        material.shininess = trackpad ? 0.36 : 0.42
        material.shaderModifiers = [
            .geometry: localCoordinates,
            .surface: """
            #pragma body
            float2 p = in.localPoint.xy + float2(0.0, \(trackpad ? "-6.40" : "0.0"));
            float2 k = abs(p - float2(0.0, 3.49)) - float2(13.54, 5.30);
            float well = max(0.0, length(max(k, float2(0.0))) - 0.43);
            float contact = 1.0 - 0.43 * exp(-well * 6.0) - 0.70 * exp(-abs(p.y - 10.40) * 1.6);
            float3 ray = reflect(-_surface.view, _surface.normal);
            float sweep = p.x * 0.056 + p.y * 0.028 + ray.x * 0.67;
            float softbox = exp(-powr(abs(sweep + 0.49), 2.0) * 5.6);
            float value = 0.76 + \(trackpad ? "0.20" : "0.50") * softbox - 0.18 * sweep;
            float face = smoothstep(-0.065, -0.01, in.localPoint.z);
            float adjusted = mix(1.0, contact * value, face);
            _surface.diffuse.rgb *= adjusted * \(trackpad ? "0.90" : "1.0");
            _surface.specular.rgb *= mix(0.38, contact, face);
            """
        ]
        return material
    }

    private static let localCoordinates = """
        #pragma varyings
        float3 localPoint;
        #pragma body
        out.localPoint = _geometry.position.xyz;
        """
}
