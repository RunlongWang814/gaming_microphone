function out = head_housing_scatter(opt)
%HEAD_HOUSING_SCATTER  麦头座（外壳 v5 + 鹅颈）对两麦端射指向性的影响（设计参考 §35）。
%   外壳和鹅颈绕麦头轴线旋转对称，两颗麦的声孔都在这条轴上（偏 0.5 mm，忽略）。轴对称物体上，
%   轴上的声压只由入射平面波的 m = 0 分量 e^{-jkx·cosθ}·J0(kr·sinθ) 决定，所以三维问题变成
%   (x, r) 平面里的二维轴对称亥姆霍兹方程：−∇·(r∇u) − k²·r·u = 0。
%   用 PDE Toolbox 二次三角形有限元，散射场形式（刚性表面 ∂(u_s + u_inc)/∂n = 0），
%   外边界是半径 R 的半圆，一阶吸收边界 ∂u/∂n + (jk + 1/R)u = 0。
%
%   步骤：
%     1. 核对：同样的程序算刚性球，和解析级数比；自己装配的载荷和 solvepde 比；
%        外边界 R = 120 / 200 mm（鹅颈截断的长度也跟着变）比指向性数字
%     2. 外壳 v5（head_v5.py 的尺寸）+ 鹅颈（按 Ø10 圆管，一直伸到外边界）：200 Hz–12 kHz，0–180°
%     3. 按 §24 的两次法（正对、背对各测一次，300 Hz–4 kHz 拟合）模拟校准：外壳造成的两麦差异会被当成
%        麦本身的差异吸收一部分。新参数（endfire_params 现在的值）：τ 按外壳造成的“有效间距”取，校准增益只用 300 Hz–2 kHz
%     4. 接到 endfire_params 的处理链（分频、EQ、高架），自由场 / 有麦头座原参数（10 mm）/ 有麦头座新参数三种情况，
%        比指向图、正后方零点、指向性指数、正前方频响
%   不算：麦头板（10 × 1 mm 薄板，两颗麦都在它同一面，影响基本一样）、海绵（对声音基本透明）。
%   图存为 图/10_麦头座对指向性的影响.png，返回结构体 out 里有全部数字。
c0 = 343e3;                        % 声速 mm/s（和 endfire_params 的 343 m/s 一样）
xm = [5.5 15.5];                   % MK1（前，A 路）、MK2（后，B 路）声孔离板尖的距离 mm
here = fileparts(mfilename('fullpath'));
EP = endfire_params();
out = struct();
if nargin && strcmp(opt, 'handles')               % 调试用：拿到内部函数句柄
    out = struct('solveAxi', @solveAxi, 'chainResp', @chainResp, 'metrics', @metrics, 'twoStep', @twoStep);
    return
end

% ---- 1. 核对
sph = struct('kind', 'sphere', 'a', 12.5, 'xs', 41.5);
fchk = [300 1000 4000 8000 12000]; tchk = [0 45 90 135 180];
Us = solveAxi(sph, fchk, tchk, xm, 120, c0);
e = 0;
for i = 1:numel(fchk)
    for j = 1:numel(tchk)
        ex = sphereExact(2 * pi * fchk(i) / c0, sph.a, sph.xs, xm, tchk(j));
        e = max(e, max(abs(squeeze(Us(i, j, :)).' - ex) ./ abs(ex)));
    end
end
out.errSphere = e;
fprintf('刚性球 vs 解析解：最大相对误差 %.2f %%（300 Hz–12 kHz，0–180°）\n', 100 * e);

hs = struct('kind', 'housing');
out.errSolvepde = checkSolvepde(hs, 4000, 30, xm, 120, c0);
fprintf('外壳：自己装配 vs solvepde（4 kHz, 30°）相对差 %.2g\n', out.errSolvepde);

% ---- 2. 外壳
fv = unique([round(logspace(log10(200), log10(12000), 41)), 300:100:4000, 5000 6000 8000 10000]);
th = 0:5:180;
tic; UH = solveAxi(hs, fv, th, xm, 120, c0); out.tSolve = toc;
fprintf('外壳：%d 个频率 × %d 个角度，用时 %.1f s\n', numel(fv), numel(th), out.tSolve);

k = 2 * pi * fv(:) / c0;
w = 2 * pi * fv(:);
ct = cosd(th);
A0 = exp(-1j * k * xm(1) * ct); B0 = exp(-1j * k * xm(2) * ct);
AH = UH(:, :, 1); BH = UH(:, :, 2);

% ---- 3. 校准和设计参数
% 原参数（2026-11-06 以前）：τ、EQ 按 10 mm 自由场（T = 29.2 us），§24 两次法的增益和延时都用 300 Hz–4 kHz
EP0 = endfire_params('sim', EP.dPhys);
icl = fv >= 300 & fv <= 4000 & mod(fv, 100) == 0;
[out.calGain, out.calDt, out.calM] = twoStep(AH(icl, [1 end]), BH(icl, [1 end]), fv(icl), [300 4000], [300 4000], EP0.T);
fprintf('原参数：两次法校准会测到 B 比 A 高 %.2f dB、晚 %.2f us，m = %.3f（自由场是 0、0、1）\n', ...
        out.calGain, out.calDt * 1e6, out.calM);
% 新参数（endfire_params 现在的值）：τ、EQ 按有效间距 EP.d；校准增益只用 EP.cal.fbandG（300 Hz–2 kHz）
% 有效间距 = 正后方来的声音在两颗麦之间的实际时间差（300 Hz–4 kHz 平均）× 声速，这里算出来核对 EP.d
tBack = -angle(BH(:, end) ./ AH(:, end)) ./ w;
out.Teff = mean(-tBack(icl));
out.dEff = out.Teff * c0;
[out.calGain2, out.calDt2, out.calM2] = twoStep(AH(icl, [1 end]), BH(icl, [1 end]), fv(icl), EP.cal.fbandG, ...
                                                EP.cal.fbandT, EP.T);
fprintf('有效间距算出来 %.2f mm（T_eff = %.2f us），endfire_params 里用 %.1f mm\n', out.dEff, out.Teff * 1e6, EP.d * 1e3);
fprintf('新参数：两次法校准会测到 %.2f dB、%.2f us，m = %.3f\n', out.calGain2, out.calDt2 * 1e6, out.calM2);

% ---- 4. 处理链
cases = {'自由场（10 mm，原参数）', A0, B0, EP0, 0, 0
         '有麦头座，原参数', AH, BH, EP0, out.calGain, out.calDt
         '有麦头座，新参数', AH, BH, EP, out.calGain2, out.calDt2};
fT = [500 1000 2000 4000 8000];
iT = arrayfun(@(f) find(fv == f), fT);
modeName = {'心形', '超心形', '全指向'};
Y = cell(3, 3);
for c = 1:3
    for m = 1:3
        Y{c, m} = chainResp(cases{c, 2}, cases{c, 3}, fv, cases{c, 4}, m, cases{c, 5}, cases{c, 6});
    end
end
out.fv = fv; out.th = th; out.AH = AH; out.BH = BH; out.Y = Y; out.cases = cases(:, 1);
for m = 1:3
    fprintf('\n%s（相对正前方 dB）：\n', modeName{m});
    fprintf('%-20s %6s %6s %6s %6s %8s %8s %10s\n', '', 'f', 'DI', '90°', '135°', '180°', '后半球', '正前方变化');
    for c = 1:3
        [di, l90, l135, l180, rh, on] = metrics(Y{c, m}, Y{1, m}, th);
        for q = iT
            fprintf('%-20s %6d %6.1f %6.1f %6.1f %8.1f %8.1f %10.1f\n', cases{c, 1}, fv(q), di(q), l90(q), ...
                    l135(q), l180(q), rh(q), on(q));
        end
    end
end
fprintf('\n每颗麦单独看，有麦头座 / 自由场 (dB)：\n%8s %12s %12s %12s %12s\n', 'f', 'A 正前方', 'B 正前方', 'A 正后方', 'B 正后方');
fprintf('%8d %12.1f %12.1f %12.1f %12.1f\n', [fT(:), 20 * log10(abs([AH(iT, 1) ./ A0(iT, 1), BH(iT, 1) ./ B0(iT, 1), ...
        AH(iT, end) ./ A0(iT, end), BH(iT, end) ./ B0(iT, end)]))].');

% 外边界（也就是鹅颈截断的长度）换成 200 mm，看指向性数字变多少
fR = unique([fv(icl), fT]);
UH2 = solveAxi(hs, fR, th, xm, 200, c0);
iR = arrayfun(@(f) find(fv == f), fR);
jc = ismember(fR, fv(icl));
[g2, dt2] = twoStep(UH2(jc, [1 end], 1), UH2(jc, [1 end], 2), fR(jc), EP.cal.fbandG, EP.cal.fbandT, EP.T);
dmax = 0;
for m = 1:2
    jT = ismember(fR, fT);
    y1 = chainResp(AH(iR(jT), :), BH(iR(jT), :), fT, EP, m, out.calGain2, out.calDt2);
    y2 = chainResp(UH2(jT, :, 1), UH2(jT, :, 2), fT, EP, m, g2, dt2);
    [d1, ~, ~, s1] = metrics(y1, y1, th);
    [d2, ~, ~, s2] = metrics(y2, y2, th);
    dmax = max([dmax; abs(d1 - d2); abs(s1 - s2)]);
end
out.errDomainDB = dmax;
fprintf('外边界 R = 120 → 200 mm：DI 和 180° 衰减最多变 %.2f dB（500 Hz–8 kHz）\n', dmax);

% ---- 图
fig = figure('Visible', 'off', 'Position', [40 40 1650 1050], 'Color', 'w');
tl = tiledlayout(fig, 2, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, sprintf(['麦头座（Ø25 外壳，前端面离 MK2 声孔 13.5 mm、离 MK1 23.5 mm）对指向性的影响：' ...
      '轴对称有限元，刚性球核对误差 %.1f %%'], 100 * out.errSphere), 'FontSize', 15);
col4 = {[0.15 0.45 0.75], [0.1 0.6 0.3], [0.85 0.45 0.1], [0.75 0.2 0.3]};

ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
plot(ax, fv, 20 * log10(abs(AH(:, 1) ./ A0(:, 1))), 'Color', col4{1}, 'LineWidth', 1.8);
plot(ax, fv, 20 * log10(abs(BH(:, 1) ./ B0(:, 1))), 'Color', col4{4}, 'LineWidth', 1.8);
plot(ax, fv, 20 * log10(abs(AH(:, end) ./ A0(:, end))), '--', 'Color', col4{1}, 'LineWidth', 1.8);
plot(ax, fv, 20 * log10(abs(BH(:, end) ./ B0(:, end))), '--', 'Color', col4{4}, 'LineWidth', 1.8);
logx(ax); ylim(ax, [-16 6]); ylabel(ax, '有麦头座 / 自由场 (dB)');
legend(ax, {'A 前麦，声音从正前方来', 'B 后麦，声音从正前方来', 'A，声音从正后方来', 'B，声音从正后方来'}, ...
       'Location', 'southwest', 'FontSize', 10);
title(ax, '(a) 每颗麦单独看：前方的声音被前端面反射回来，3 kHz 以上起伏', 'FontSize', 11, 'FontWeight', 'normal');

ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
plot(ax, fv, -angle(BH(:, 1) ./ AH(:, 1)) ./ w * 1e6, 'Color', col4{2}, 'LineWidth', 1.8);
plot(ax, fv, tBack * 1e6, 'Color', col4{3}, 'LineWidth', 1.8);
yline(ax, EP0.T * 1e6, ':', '+T = d/c = 29.2 \mus', 'FontSize', 10, 'LabelHorizontalAlignment', 'left');
yline(ax, -EP0.T * 1e6, ':', '−T（自由场的正后方）', 'FontSize', 10, 'LabelVerticalAlignment', 'bottom');
yline(ax, -out.Teff * 1e6, '-.', sprintf('−T_{eff} = −%.1f \\mus（有效间距 %.1f mm）', out.Teff * 1e6, out.dEff), ...
      'FontSize', 10, 'LabelHorizontalAlignment', 'left');
logx(ax); ylim(ax, [-40 55]); ylabel(ax, 'B 比 A 晚 (\mus)');
legend(ax, {'声音从正前方来', '声音从正后方来'}, 'Location', 'northwest', 'FontSize', 10);
title(ax, '(b) 两颗麦的时间差：外壳让声学间距从 10 mm 缩到约 8.7 mm', 'FontSize', 11, 'FontWeight', 'normal');

fp = [1000 2000 4000 8000];
for m = 1:2
    pax = polaraxes(tl); pax.Layout.Tile = 2 + m; hold(pax, 'on');
    for q = 1:4
        i = find(fv == fp(q));
        for c = [3 1]
            yy = abs(Y{c, m}(i, :)) / abs(Y{c, m}(i, 1));
            r = max(20 * log10([yy, fliplr(yy(1:end-1))]) + 30, 0);
            ls = '-'; lw = 2; if c == 1, ls = ':'; lw = 1.3; end
            polarplot(pax, deg2rad([th, 360 - fliplr(th(1:end-1))]), r, ls, 'Color', col4{q}, 'LineWidth', lw);
        end
    end
    pax.ThetaZeroLocation = 'top'; pax.ThetaDir = 'clockwise'; pax.RLim = [0 30];
    pax.RTick = [0 10 20 30]; pax.RTickLabel = {'−30', '−20', '−10', '0 dB'};
    legend(pax, {'1 kHz 有座', '1 kHz 自由场', '2 kHz', '', '4 kHz', '', '8 kHz', ''}, 'Location', 'southoutside', ...
           'NumColumns', 4, 'FontSize', 10);
    title(pax, sprintf('(%c) %s：实线有麦头座（新参数），点线自由场', 'b' + m, modeName{m}), ...
          'FontSize', 11, 'FontWeight', 'normal');
end

ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
ls = {':', '-', '--'}; lw = [1.4 2 2];
cc = {[0.4 0.4 0.4], [0.75 0.2 0.3], [0.1 0.6 0.3]};
for c = 1:3
    [~, ~, ~, l180] = metrics(Y{c, 1}, Y{1, 1}, th);
    plot(ax, fv, l180, ls{c}, 'Color', cc{c}, 'LineWidth', lw(c));
end
logx(ax); ylim(ax, [-60 0]); ylabel(ax, '正后方相对正前方 (dB)');
legend(ax, {'自由场', '有麦头座，原参数（按 10 mm）', sprintf('有麦头座，新参数：τ 按 %.1f mm，校准增益只用 300 Hz–2 kHz', EP.d * 1e3)}, ...
       'Location', 'southwest', 'FontSize', 9);
title(ax, '(e) 心形的正后方零点：麦头座把它填到约 −20 dB，新参数拉回来', 'FontSize', 11, 'FontWeight', 'normal');

ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
cm = {[0.1 0.6 0.3], [0.75 0.2 0.3]};
for m = 1:2
    for c = 1:3
        di = metrics(Y{c, m}, Y{1, m}, th);
        plot(ax, fv, di, ls{c}, 'Color', cm{m}, 'LineWidth', lw(c));
    end
end
logx(ax); ylim(ax, [0 8]); ylabel(ax, '指向性指数 DI (dB)');
legend(ax, {'心形 自由场', '心形 有座 原参数', '心形 有座 新参数', '超心形 自由场', '超心形 有座 原参数', '超心形 有座 新参数'}, ...
       'Location', 'southeast', 'FontSize', 9, 'NumColumns', 2);
xline(ax, EP.fc, ':', sprintf('分频 %d Hz', EP.fc), 'FontSize', 10, 'LabelVerticalAlignment', 'top', 'HandleVisibility', 'off');
title(ax, '(f) 指向性指数：麦头座的影响不到 1 dB（8 kHz 以上除外）', 'FontSize', 11, 'FontWeight', 'normal');

outPng = fullfile(here, '图', '10_麦头座对指向性的影响.png');
exportgraphics(fig, outPng, 'Resolution', 110);
close(fig);
fprintf('\nsaved %s\n', outPng);
end

% =====================================================================================================
function U = solveAxi(geo, f, th, xm, R, c0)
% 返回 U(频率, 角度, 麦)：两颗麦处的总声压（入射 + 散射），入射平面波幅度 1、在 x = 0 处相位 0
[model, msh, cls, micNode, xc] = buildModel(geo, R, xm);
% 所有系数都和 k 成多项式关系，只装配一次：S(k) = K − k²·M + (jk + 1/R)·Q（外边界上 ρ = R）
specifyCoefficients(model, 'm', 0, 'd', 0, 'c', @(rg, s) rg.y, 'a', @(rg, s) rg.y, 'f', 0);
applyBoundaryCondition(model, 'neumann', 'Edge', find(cls == 2), 'q', @(L, s) L.y, 'g', 0);
FEM = assembleFEMatrices(model, 'none');
E = scatterEdges(msh, cls);
U = zeros(numel(f), numel(th), 2);
N = size(msh.Nodes, 2);
for i = 1:numel(f)
    k = 2 * pi * f(i) / c0;
    S = FEM.K - k ^ 2 * FEM.A + (1j * k + 1 / R) * FEM.Q;
    G = loadVec(E, k, th, N);
    us = S \ G;
    for q = 1:2
        U(i, :, q) = us(micNode(q), :) + exp(-1j * k * xm(q) * cosd(th));
    end
end
end

function [model, msh, cls, micNode, xc] = buildModel(geo, R, xm)
xc = 35;                                          % 外边界半圆的圆心（大致在麦和外壳中间）
C1 = [1; xc; 0; R; zeros(6, 1)];
R1 = [3; 4; xc - R - 5; xc + R + 5; xc + R + 5; xc - R - 5; 0; 0; R + 5; R + 5];
switch geo.kind
    case 'sphere'
        P1 = [1; geo.xs; 0; geo.a; zeros(6, 1)];
    case 'housing'
        % 外壳 v5（head_v5.py）：前端面 x 29，Ø25，前后外沿 1 mm 倒角，x 55 起收到 Ø20，后端面 x 66.4；
        % 鹅颈按 Ø10 圆管，一直伸出外边界。多边形往 r < 0 多画 1 mm，减出来的边界干净
        xe = xc + R + 20;
        px = [29 29 30 55 65.4 66.4 66.4 xe xe];
        pr = [-1 11.5 12.5 12.5 10 9 5 5 -1];
        P1 = [2; numel(px); px(:); pr(:)];
end
% 两颗麦之间加一个小三角形子区域，让两个声孔位置成为几何顶点，网格在那里正好有节点
P2 = [2; 3; xm(1); xm(2); mean(xm); 0; 0; 4];
n = max([numel(C1), numel(R1), numel(P1), numel(P2)]);
pad = @(v) [v; zeros(n - numel(v), 1)];
gd = [pad(C1) pad(R1) pad(P1) pad(P2)];
dl = decsg(gd, '((C1*R1)+P2)-P1', char('C1', 'R1', 'P1', 'P2')');
model = createpde(1);
geometryFromEdges(model, dl);
msh = generateMesh(model, 'Hmax', 2, 'Hmin', 0.2, 'GeometricOrder', 'quadratic');
micNode = findNodes(msh, 'nearest', [xm(:)'; 0 0]);
assert(max(abs(msh.Nodes(:, micNode) - [xm(:)'; 0 0]), [], 'all') < 1e-9, '声孔位置没有网格节点');
ne = model.Geometry.NumEdges;
assert(ne == size(dl, 2));
cls = zeros(1, ne);                               % 0 内部边，1 轴，2 外边界，3 刚性表面
for e = 1:ne
    p = msh.Nodes(:, findNodes(msh, 'region', 'Edge', e));
    if dl(6, e) > 0 && dl(7, e) > 0, cls(e) = 0;
    elseif all(abs(p(2, :)) < 1e-9), cls(e) = 1;
    elseif all(abs(hypot(p(1, :) - xc, p(2, :)) - R) < 1e-6), cls(e) = 2;
    else, cls(e) = 3;
    end
end
end

function E = scatterEdges(msh, cls)
% 刚性表面上的二次边（角点 a、中点 m、角点 b），以及每条边外法线的朝向（离开流体、指向物体）
nd = false(1, size(msh.Nodes, 2));
nd(findNodes(msh, 'region', 'Edge', find(cls == 3))) = true;
T = msh.Elements;                                 % 6 × Ne：[1 2 3 中(1,2) 中(2,3) 中(3,1)]
p = msh.Nodes;
assert(median(vecnorm(p(:, T(4, :)) - (p(:, T(1, :)) + p(:, T(2, :))) / 2)) < 1e-9, '二次单元节点顺序和预期不一样');
ed = [T([1 4 2 3], :), T([2 5 3 1], :), T([3 6 1 2], :)];   % 每列：a m b 对角
keep = nd(ed(1, :)) & nd(ed(2, :)) & nd(ed(3, :));
ed = ed(:, keep);
key = sort(ed([1 3], :), 1)';
[~, ~, ic] = unique(key, 'rows');
cnt = accumarray(ic, 1);
ed = ed(:, cnt(ic) == 1);                         % 只属于一个三角形的边才是边界边
E.idx = ed(1:3, :)';
E.pa = p(:, ed(1, :))'; E.pm = p(:, ed(2, :))'; E.pb = p(:, ed(3, :))';
chord = E.pb - E.pa;
nrm = [chord(:, 2), -chord(:, 1)];
s = sign(sum(nrm .* (p(:, ed(4, :))' - E.pa), 2));
E.sgn = -s;                                       % 法线背离对角 → 指向物体内部
end

function G = loadVec(E, k, th, N)
% 刚性表面上的诺伊曼载荷：G_i = ∫ g·φ_i ds，g = −r·(n·∇u_inc)，u_inc = e^{−jkx·cosθ}·J0(kr·sinθ)
xi = [-0.861136311594053 -0.339981043584856 0.339981043584856 0.861136311594053];
wq = [0.347854845137454 0.652145154862546 0.652145154862546 0.347854845137454];
G = zeros(N, numel(th));
for q = 1:4
    s = xi(q);
    Na = s * (s - 1) / 2; Nm = 1 - s ^ 2; Nb = s * (s + 1) / 2;
    X = Na * E.pa + Nm * E.pm + Nb * E.pb;
    t = (s - 0.5) * E.pa - 2 * s * E.pm + (s + 0.5) * E.pb;
    J = vecnorm(t, 2, 2);
    nx = E.sgn .* t(:, 2) ./ J; ny = -E.sgn .* t(:, 1) ./ J;
    for j = 1:numel(th)
        c = cosd(th(j)); sn = sind(th(j));
        ph = exp(-1j * k * X(:, 1) * c);
        dux = -1j * k * c * ph .* besselj(0, k * X(:, 2) * sn);
        dur = -k * sn * ph .* besselj(1, k * X(:, 2) * sn);
        gq = -X(:, 2) .* (nx .* dux + ny .* dur) .* J * wq(q);
        G(:, j) = G(:, j) + accumarray(E.idx(:, 1), gq * Na, [N 1]) + accumarray(E.idx(:, 2), gq * Nm, [N 1]) + ...
                  accumarray(E.idx(:, 3), gq * Nb, [N 1]);
    end
end
end

function d = checkSolvepde(geo, f, th, xm, R, c0)
% 同一个问题用 PDE Toolbox 自带的 solvepde（它自己处理 g）算一遍，和上面自己装配的结果比
[model, ~, cls, micNode] = buildModel(geo, R, xm);
k = 2 * pi * f / c0;
specifyCoefficients(model, 'm', 0, 'd', 0, 'c', @(rg, s) rg.y, 'a', @(rg, s) -k ^ 2 * rg.y, 'f', 0);
applyBoundaryCondition(model, 'neumann', 'Edge', find(cls == 2), 'q', @(L, s) L.y * (1j * k + 1 / R), 'g', 0);
c = cosd(th); sn = sind(th);
gfun = @(L, s) -L.y .* exp(-1j * k * L.x * c) .* (L.nx .* (-1j * k * c) .* besselj(0, k * L.y * sn) + ...
                                                 L.ny .* (-k * sn) .* besselj(1, k * L.y * sn));
applyBoundaryCondition(model, 'neumann', 'Edge', find(cls == 3), 'g', gfun);
res = solvepde(model);
u1 = res.NodalSolution(micNode).' + exp(-1j * k * xm * c);
u2 = squeeze(solveAxi(geo, f, th, xm, R, c0)).';
d = max(abs(u1 - u2) ./ abs(u1));
end

function p = sphereExact(k, a, xs, xp, th)
% 刚性球散射的解析级数（e^{jωt}，h_n 取第二类），观察点在轴上 (xp, 0)
d = [cosd(th), sind(th)];
p = zeros(1, numel(xp));
ka = k * a;
jn = @(n, z) sqrt(pi ./ (2 * z)) .* besselj(n + 0.5, z);
yn = @(n, z) sqrt(pi ./ (2 * z)) .* bessely(n + 0.5, z);
for i = 1:numel(xp)
    v = [xp(i) - xs, 0]; rr = norm(v); cg = (v * d') / rr; kr = k * rr;
    s = 0;
    for n = 0:60
        jp = jn(n - 1, ka) - (n + 1) / ka * jn(n, ka);
        yp = yn(n - 1, ka) - (n + 1) / ka * yn(n, ka);
        P = legendre(n, cg); P = P(1);
        s = s + (-1j) ^ n * (2 * n + 1) * (jn(n, kr) - jp / (jp - 1j * yp) * (jn(n, kr) - 1j * yn(n, kr))) * P;
    end
    p(i) = s * exp(-1j * k * xs * d(1));
end
end

function [g, dt, m] = twoStep(A, B, f, gband, tband, T)
% §24 的两次法（endfire_cal / endfire_cal_combine 的算法）：A、B 的列 1 = 正对声源，列 2 = 背对声源
% 声场是确定的，相干函数处处为 1，所以加权是均匀的。gband / tband：增益、延时各用哪段频率拟合
f = f(:);
w = 2 * pi * f;
ig = f >= gband(1) & f <= gband(2);
it = f >= tband(1) & f <= tband(2);
tau = zeros(1, 2); gg = zeros(1, 2);
for c = 1:2
    ph = angle(conj(A(:, c)) .* B(:, c));
    tau(c) = -sum(w(it) .* ph(it)) / sum(w(it) .^ 2);
    gg(c) = mean(20 * log10(abs(B(ig, c) ./ A(ig, c))));
end
g = mean(gg); dt = mean(tau);
m = (tau(1) - tau(2)) / (2 * T);
end

function y = chainResp(A, B, f, EP, m, gdB, dt)
% endfire_chain 的频域版：B 乘校准增益 → 分数延时 τ − Δt → A − B → 漏积分器 + 高架 → LR4 高通；(A + B)/2 → LR4 低通
f = f(:);
w = 2 * pi * f;
hLP = freqz(EP.sosLP(1, 1:3), EP.sosLP(1, 4:6), f, EP.fs) .^ 2;
hHP = freqz(EP.sosHP(1, 1:3), EP.sosHP(1, 4:6), f, EP.fs) .^ 2;
Bc = B * 10 ^ (-gdB / 20);
if m == 3
    y = (A + Bc) / 2;
    return
end
eq = freqz(EP.eqB(m, :), EP.eqA(m, :), f, EP.fs) .* freqz(EP.shelf(m, 1:3), EP.shelf(m, 4:6), f, EP.fs);
y = hLP .* (A + Bc) / 2 + hHP .* eq .* (A - Bc .* exp(-1j * w * (EP.tau(m) - dt)));
end

function [di, l90, l135, l180, rh, on] = metrics(y, yref, th)
% 指向性指数（绕轴对称）、几个角度相对正前方的 dB、后半球平均、正前方相对参考的变化
t = deg2rad(th);
P = abs(y) .^ 2;
di = 10 * log10(2 * P(:, 1) ./ trapz(t, P .* sin(t), 2));
L = 10 * log10(P ./ P(:, 1));
l90 = L(:, th == 90); l135 = L(:, th == 135); l180 = L(:, th == 180);
b = th >= 90;
rh = 10 * log10(trapz(t(b), P(:, b) .* sin(t(b)), 2) ./ trapz(t(b), sin(t(b))) ./ P(:, 1));
on = 20 * log10(abs(y(:, 1)) ./ abs(yref(:, 1)));
end

function logx(ax)
set(ax, 'XScale', 'log'); xlim(ax, [200 12000]);
xticks(ax, [250 500 1000 2000 4000 8000]); xticklabels(ax, {'250', '500', '1k', '2k', '4k', '8k'});
xlabel(ax, '频率 (Hz)');
end
