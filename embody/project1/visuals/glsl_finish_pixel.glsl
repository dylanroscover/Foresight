// the finish every look shares: a little colour fringing toward the corners, a filmic curve, a vignette, grain.
// the looks write linear light, as bright as they like; this brings it to the screen.
uniform float uFrame;      // any number that changes every frame, for the grain

out vec4 fragColor;

vec3 filmic(vec3 x)
{
	// narkowicz's fit of the aces curve
	return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

void main()
{
	vec2 uv = vUV.st, c = uv - 0.5;
	float r2 = dot(c, c);
	vec2 fringe = c * r2 * 0.012;
	vec3 col = vec3(texture(sTD2DInputs[0], uv + fringe).r, texture(sTD2DInputs[0], uv).g, texture(sTD2DInputs[0], uv - fringe).b);
	col *= 1.0 - 0.55 * smoothstep(0.12, 0.62, r2);
	col = filmic(col * 0.9);
	col = pow(col, vec3(1.0 / 2.2));
	col += (hash(gl_FragCoord.xy + uFrame * 17.0) - 0.5) * 0.028;
	fragColor = TDOutputSwizzle(vec4(max(col, 0.0), 1.0));
}
