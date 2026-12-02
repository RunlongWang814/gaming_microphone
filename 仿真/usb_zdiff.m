%% USB D+/D- differential impedance on JLC04161H-7628 (top layer over In1 GND), 2-D field solver
f = 500e6; h = 0.2104e-3; t = 35e-6; er = 4.4;
cu = metal("Copper");
fprintf('check  w 0.20 s 0.20: no mask %.1f ohm, with mask %.1f ohm\n', ...
    zdiff(0.2e-3, 0.2e-3, h, t, er, cu, f, false), zdiff(0.2e-3, 0.2e-3, h, t, er, cu, f, true));
W = [0.12 0.15 0.18 0.20 0.22 0.25] * 1e-3;
S = [0.15 0.18 0.20 0.25] * 1e-3;
Z = zeros(numel(W), numel(S));
for i = 1:numel(W)
    for j = 1:numel(S)
        Z(i, j) = zdiff(W(i), S(j), h, t, er, cu, f, true);
    end
end
fprintf('\nZdiff (ohm, with solder mask), rows = width mm, cols = gap mm\n        ');
fprintf('%7.2f', S * 1e3); fprintf('\n');
for i = 1:numel(W)
    fprintf('w %.2f ', W(i) * 1e3); fprintf('%7.1f', Z(i, :)); fprintf('\n');
end
% single-ended Z0 of one 0.2 mm trace (for reference)
fprintf('\nsingle 0.20 mm trace (mask): Z0 = %.1f ohm\n', zsingle(0.2e-3, h, t, er, cu, f));

function Zd = zdiff(w, s, h, t, er, cu, f, mask)
sub = dielectric(Name="Prepreg7628", EpsilonR=er, LossTangent=0.02, Thickness=h);
s1 = trace2D; s1.Type = 'Signal'; s1.Shape = shape.Rectangle(Length=w, Width=t); s1.Shape.Center = [-(w + s) / 2 0]; s1.Conductor = cu;
s2 = trace2D; s2.Type = 'Signal'; s2.Shape = shape.Rectangle(Length=w, Width=t); s2.Shape.Center = [(w + s) / 2 0]; s2.Conductor = cu;
g = trace2D; g.Type = 'Ground'; g.Shape = shape.Rectangle(Length=4e-3, Width=t); g.Conductor = cu;
if mask
    sm = dielectric(Name="SolderMask", EpsilonR=3.8, LossTangent=0.02, Thickness=t + 20e-6);
    L = {sm, [s1, s2], sub, g};
else
    L = {[s1, s2], sub, g};
end
p = pcb2D(BoardWidth=4e-3, Layers=L);
r = rlgc(p, f);
Zd = 2 * sqrt((r.L(1, 1) - r.L(1, 2)) / (r.C(1, 1) - r.C(1, 2)));
end

function Z0 = zsingle(w, h, t, er, cu, f)
sub = dielectric(Name="Prepreg7628", EpsilonR=er, LossTangent=0.02, Thickness=h);
s1 = trace2D; s1.Type = 'Signal'; s1.Shape = shape.Rectangle(Length=w, Width=t); s1.Conductor = cu;
g = trace2D; g.Type = 'Ground'; g.Shape = shape.Rectangle(Length=4e-3, Width=t); g.Conductor = cu;
sm = dielectric(Name="SolderMask", EpsilonR=3.8, LossTangent=0.02, Thickness=t + 20e-6);
p = pcb2D(BoardWidth=4e-3, Layers={sm, s1, sub, g});
r = rlgc(p, f);
Z0 = sqrt(r.L / r.C);
end
