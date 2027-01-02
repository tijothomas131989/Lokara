    // How far a point of a plant is carried by the wind. The same in every
    // material that moves, so that leaves stay on their branches.
    //
    // wind: where it goes (x, z), its strength (1 is 10 m/s), 1 for loose blades
    // beat: where the gusts, the swing and the trembling are, as angles
    // sway: lean in metres at 1 m height, trembling in metres
    vec3 carried(highp vec3 at, highp vec3 root) {
        highp vec4 wind = materialParams.wind;
        highp vec4 beat = materialParams.beat;
        highp vec2 sway = materialParams.sway;
        float high = max(at.y - root.y, 0.0);
        highp vec2 stand = mix(root.xz, at.xz, wind.w);

        // Gusts cross the land with the wind: a long one and a short one.
        highp float along = dot(stand, wind.xy);
        highp float across = dot(stand, vec2(-wind.y, wind.x));
        float gust = 0.55
                + 0.30 * sin(along * 0.11 - beat.x + sin(across * 0.07) * 1.4)
                + 0.15 * sin(along * 0.37 - beat.y + across * 0.16);

        // Around that lean the plant swings at its own pace.
        highp float own = dot(stand, vec2(1.7, 2.3));
        float swing = sin(beat.z + own);
        float side = sin(beat.z * 2.0 + own * 1.9);
        float lean = sway.x * high * high * wind.z;
        vec2 push = wind.xy * lean * gust * (1.0 + 0.35 * swing)
                + vec2(-wind.y, wind.x) * lean * 0.16 * side;

        // A stem bends but does not get longer.
        float far = length(push);
        float most = high * 0.8;
        float held = far > 1e-5 ? most * tanh(far / max(most, 1e-4)) / far : 0.0;
        push *= held;
        vec3 move = vec3(push.x, -dot(push, push) / max(2.0 * high, 0.02), push.y);

        float tremble = sway.y * wind.z * (0.4 + 0.6 * gust);
        highp vec3 leaf = at * vec3(5.1, 6.7, 5.9);
        move += tremble * vec3(
                sin(beat.w + leaf.x + leaf.y),
                sin(beat.w * 2.0 + leaf.z - leaf.x),
                sin(beat.w + leaf.y - leaf.z));
        return move;
    }

    void materialVertex(inout MaterialVertexInputs material) {
        if (materialParams.wind.z > 0.0) {
            highp mat4 place = getWorldFromModelMatrix();
            highp vec3 root = (getUserWorldFromWorldMatrix() * vec4(place[3].xyz, 1.0)).xyz;
            highp vec3 at = (getUserWorldFromWorldMatrix() * vec4(material.worldPosition.xyz, 1.0)).xyz;
            material.worldPosition.xyz += carried(at, root);
        }
    }
