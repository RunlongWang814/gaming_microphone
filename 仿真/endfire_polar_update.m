function endfire_polar_update(pat, info)
%ENDFIRE_POLAR_UPDATE  更新实时指向图窗口。Simulink 测试台 endfire_harness 每 0.1 s 调用一次。
%   pat ：13 × 6，各方向在 250 / 500 / 1k / 2k / 4k / 8k Hz 倍频程的灵敏度（dB，相对正前方）
%   info：[模式, 失配增益 dB, 失配时间差 us, 校准增益 dB, 校准时间差 us, 自动校准 0/1]
%   基础工作区里有 endfire_noplot = true 时不画（命令行批量仿真用）。
persistent fig pax hl ht
if evalin('base', 'exist(''endfire_noplot'', ''var'') == 1 && endfire_noplot')
    return
end
EP = evalin('base', 'EP');
sel = 2:6;                                         % 画 500 Hz – 8 kHz 这 5 个倍频程
if isempty(fig) || ~isvalid(fig)
    fig = figure('Name', '端射差分：实时指向图', 'NumberTitle', 'off', 'Position', [80 80 600 660]);
    pax = polaraxes(fig); hold(pax, 'on');
    pax.ThetaZeroLocation = 'top'; pax.ThetaDir = 'clockwise';
    pax.RLim = [-30 1]; pax.RTick = -30:10:0;
    hl = gobjects(1, numel(sel));
    for k = 1:numel(sel)
        hl(k) = polarplot(pax, NaN, NaN, 'LineWidth', 1.6);
    end
    legend(pax, compose('%g Hz', EP.bands(sel)), 'Location', 'southoutside', 'NumColumns', 5);
    ht = title(pax, '');
end
ang = EP.angles(:);
th = deg2rad([ang; 360 - flipud(ang(1:end-1))]);
for k = 1:numel(sel)
    g = pat(:, sel(k));
    set(hl(k), 'ThetaData', th, 'RData', max([g; flipud(g(1:end-1))], -30));
end
names = {'心形', '超心形', '全指向'};
mode = min(max(round(info(1)), 1), 3);
if info(6)
    cal = '校准：自动（等于失配）';
else
    cal = sprintf('校准：%+.2f dB / %+.1f us', info(4), info(5));
end
ht.String = {sprintf('%s    1 kHz 前后比 %.1f dB', names{mode}, -pat(end, 3)), ...
    sprintf('失配：%+.2f dB / %+.1f us    %s', info(2), info(3), cal)};
drawnow limitrate
end
