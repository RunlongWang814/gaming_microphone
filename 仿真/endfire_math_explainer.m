function endfire_math_explainer()
%ENDFIRE_MATH_EXPLAINER  一张图讲清楚两麦端射差分的数学原理（设计参考 §4、§22、§34）。
%   (a)(b) 1 kHz 正弦从正前方、正后方入射时 A、延时后的 B 和输出 y = A - B(t - τ)
%   (c) 1 kHz 指向图：|1 - e^{-jω(τ + T cosθ)}|，和小间距近似 α + (1 - α)cosθ
%   (d) 正前方频响：差分原始响应、漏积分器补偿后、250 Hz 分频合成后的最终响应
%   参数全部取自 endfire_params.m，图存为 图/9_工作原理数学图解.png。
EP = endfire_params('sim', 0.010);   % 讲原理用 10 mm 自由场；实际装在外壳里按有效间距 8.7 mm 算（§35）
T = EP.T; f0 = 1000; w0 = 2 * pi * f0;
here = fileparts(mfilename('fullpath'));
fig = figure('Visible', 'off', 'Position', [60 60 1500 1100], 'Color', 'w');
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'loose', 'Padding', 'compact');
title(tl, sprintf('两麦端射差分：d = %.0f mm，T = d/c = %.1f \\mus，心形 \\tau = T，超心形 \\tau = 0.577T', ...
      EP.d * 1e3, T * 1e6), 'FontSize', 16);

% ---- (a)(b) 时域：心形，τ = T
t = linspace(0, 2e-3, 2000);
tau = EP.tau(1);
cases = {0, '(a) 声音从正前方来（\theta = 0°）：B 比 A 晚 T，再延时 \tau，两者错开，相减留下信号'; ...
         180, '(b) 声音从正后方来（\theta = 180°）：B 比 A 早 T，延时 \tau = T 后和 A 完全重合，相减为 0'};
for k = 1:2
    ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
    th = cases{k, 1};
    dt = T * cosd(th);                       % B 比 A 晚 d·cosθ / c
    A = sin(w0 * t);
    Bd = sin(w0 * (t - dt - tau));           % B 再延时 τ
    y = A - Bd;
    plot(ax, t * 1e3, A, 'Color', [0.15 0.45 0.75], 'LineWidth', 1.6);
    plot(ax, t * 1e3, Bd, '--', 'Color', [0.85 0.45 0.1], 'LineWidth', 1.6);
    plot(ax, t * 1e3, y, 'Color', [0.1 0.6 0.3], 'LineWidth', 2.2);
    ylim(ax, [-1.6 1.6]); xlabel(ax, '时间 (ms)');
    legend(ax, {'A(t)：前麦', 'B(t - \tau)：后麦再延时 \tau', 'y = A - B(t - \tau)'}, 'Location', 'southoutside', ...
           'Orientation', 'horizontal', 'FontSize', 11);
    title(ax, cases{k, 2}, 'FontSize', 12, 'FontWeight', 'normal');
end

% ---- (c) 指向图 @ 1 kHz
thd = linspace(0, 360, 721);
pax = polaraxes(tl); pax.Layout.Tile = 3;
hold(pax, 'on');
names = {'心形 \alpha = 0.5', '超心形 \alpha = 0.366'};
colr = {[0.1 0.6 0.3], [0.75 0.2 0.3]};
for m = 1:2
    tm = EP.tau(m);
    H = abs(1 - exp(-1j * w0 * (tm + T * cosd(thd))));
    H = H / max(H);
    polarplot(pax, deg2rad(thd), H, 'Color', colr{m}, 'LineWidth', 2.2);
    a = tm / (tm + T);
    polarplot(pax, deg2rad(thd), abs(a + (1 - a) * cosd(thd)), ':', 'Color', colr{m}, 'LineWidth', 1.4);
end
polarplot(pax, deg2rad(thd), ones(size(thd)), 'Color', [0.4 0.4 0.4], 'LineWidth', 1.6);
pax.ThetaZeroLocation = 'top'; pax.ThetaDir = 'clockwise'; pax.RLim = [0 1.05];
legend(pax, {names{1}, '近似 \alpha + (1-\alpha)cos\theta', names{2}, '近似', '全指向 (A + B)/2'}, ...
       'Location', 'southoutside', 'NumColumns', 3, 'FontSize', 11);
title(pax, '(c) 1 kHz 指向图（实线精确值，点线小间距近似）：0° 是嘴的方向', 'FontSize', 12, 'FontWeight', 'normal');

% ---- (d) 正前方频响
ax = nexttile(tl, 4); hold(ax, 'on'); grid(ax, 'on');
f = logspace(log10(50), log10(20e3), 600);
w = 2 * pi * f;
[hLP, ~] = freqz(EP.sosLP(1, 1:3), EP.sosLP(1, 4:6), f, EP.fs); hLP = hLP .^ 2;
[hHP, ~] = freqz(EP.sosHP(1, 1:3), EP.sosHP(1, 4:6), f, EP.fs); hHP = hHP .^ 2;
sumAB = (1 + exp(-1j * w * T)) / 2;                  % 正前方 (A + B)/2
for m = 1:2
    tm = EP.tau(m);
    D = 1 - exp(-1j * w * (T + tm));                 % 正前方 A - B(t - τ)
    eq = freqz(EP.eqB(m, :), EP.eqA(m, :), f, EP.fs) .* freqz(EP.shelf(m, 1:3), EP.shelf(m, 4:6), f, EP.fs);
    final = hLP .* sumAB + hHP .* eq .* D;
    if m == 1
        plot(ax, f, 20 * log10(abs(D)), 'Color', colr{1}, 'LineWidth', 1.4, 'LineStyle', '--');
        plot(ax, f, 20 * log10(abs(eq)), 'Color', [0.55 0.55 0.55], 'LineWidth', 1.4, 'LineStyle', '-.');
    end
    plot(ax, f, 20 * log10(abs(final)), 'Color', colr{m}, 'LineWidth', 2.2);
end
plot(ax, f, 20 * log10(abs(sumAB)), 'Color', [0.4 0.4 0.4], 'LineWidth', 1.4);
xline(ax, EP.fc, ':', sprintf('分频 %d Hz', EP.fc), 'LabelVerticalAlignment', 'bottom', 'FontSize', 11);
set(ax, 'XScale', 'log'); xlim(ax, [50 20e3]); ylim(ax, [-40 30]);
xticks(ax, [100 250 500 1e3 2e3 5e3 1e4 2e4]); xticklabels(ax, {'100', '250', '500', '1k', '2k', '5k', '10k', '20k'});
xlabel(ax, '频率 (Hz)'); ylabel(ax, '相对单颗麦 (dB)');
legend(ax, {'心形差分原始 |A - B(t-\tau)|：低频 6 dB/倍频程下降', '补偿 EQ（漏积分器 + 高架）', ...
            '心形最终输出', '超心形最终输出', '全指向 (A + B)/2'}, 'Location', 'southeast', 'FontSize', 10);
title(ax, '(d) 正前方频响：差分让低频变小，EQ 补回来，250 Hz 以下换成全指向', 'FontSize', 12, 'FontWeight', 'normal');

out = fullfile(here, '图', '9_工作原理数学图解.png');
exportgraphics(fig, out, 'Resolution', 120);
close(fig);
fprintf('saved %s\n', out);
end
