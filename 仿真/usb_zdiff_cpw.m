%% USB pair (0.25 / 0.18 mm, JLC04161H-7628) with a top-layer GND pour at gap g on both sides
f = 500e6; h = 0.2104e-3; t = 35e-6; er = 4.4; cu = metal("Copper");
w = 0.25e-3; s = 0.18e-3;
G = [0.15 0.25 0.35 0.5 0.75 1.0] * 1e-3;
fprintf('no top pour: %.1f ohm\n', zd(w, s, Inf, h, t, er, cu, f));
for g = G
    fprintf('pour gap %.2f mm: %.1f ohm\n', g * 1e3, zd(w, s, g, h, t, er, cu, f));
end

function Z = zd(w, s, g, h, t, er, cu, f)
sub = dielectric(Name="Prepreg7628", EpsilonR=er, LossTangent=0.02, Thickness=h);
sm = dielectric(Name="SolderMask", EpsilonR=3.8, LossTangent=0.02, Thickness=t + 20e-6);
mk = @(x, wd, ty) setfield(setfield(setfield(trace2D, 'Type', ty), 'Shape', shape.Rectangle(Length=wd, Width=t, Center=[x 0])), 'Conductor', cu);
s1 = mk(-(w + s) / 2, w, 'Signal'); s2 = mk((w + s) / 2, w, 'Signal');
top = [s1, s2];
if isfinite(g)
    gw = 2e-3; xe = s / 2 + w + g + gw / 2;
    top = [mk(-xe, gw, 'Ground'), s1, s2, mk(xe, gw, 'Ground')];
end
gnd = mk(0, 8e-3, 'Ground');
p = pcb2D(BoardWidth=8e-3, Layers={sm, top, sub, gnd});
r = rlgc(p, f);
Z = 2 * sqrt((r.L(1, 1) - r.L(1, 2)) / (r.C(1, 1) - r.C(1, 2)));
end
