%% endfire_codegen.m —— 用 Embedded Coder 把 endfire_dsp 生成 STM32H743（Cortex-M7）用的 C 代码
% 生成 1 路、每帧 96 个 96 kHz 样本（1 ms）的版本，输出每帧 48 个 48 kHz 样本，正好对上 USB 的 1 ms 帧。
% 代码放到纯英文路径 %USERPROFILE%\endfire_codegen（本项目路径有中文，CubeIDE / GCC 有时会出错），
% 再把 .c / .h 复制一份到本文件夹下的“生成代码”里，方便查看。
%
% 固件里怎么用（每 1 ms，在 DFSDM 的 DMA 半满 / 全满回调里）：
%   上电时先调用一次 endfire_dsp_initialize();
%   1. 两路 DFSDM 结果转成 float（满量程 ±1），填进 endfire_dsp_U.A_96k[96]、endfire_dsp_U.B_96k[96]
%   2. endfire_dsp_U.mode = 1 / 2 / 3（读指向开关）；endfire_dsp_U.cal_gain_dB、cal_dt_us = Flash 里存的校准值
%   3. 调用 endfire_dsp_step();
%   4. endfire_dsp_Y.Y_48k[48] 就是这 1 ms 的 48 个输出样本，后面再接增益旋钮、降噪、限幅，然后送 USB
%   只要 endfire_dsp.c / .h、endfire_dsp_private.h、endfire_dsp_types.h、rtwtypes.h 和 rt_nonfinite / rtGetInf / rtGetNaN；
%   ert_main.c 只是示例，不用。

here = fileparts(mfilename('fullpath'));
addpath(here);
out = fullfile(getenv('USERPROFILE'), 'endfire_codegen');
if ~isfolder(out), mkdir(out); end
old = Simulink.fileGenControl('getConfig');
Simulink.fileGenControl('set', 'CodeGenFolder', out, 'CacheFolder', out, 'createDir', true);
assignin('base', 'EP', endfire_params('codegen'));
mdl = 'endfire_dsp';
wasLoaded = bdIsLoaded('endfire_harness');
if wasLoaded, close_system('endfire_harness', 0); end
if bdIsLoaded(mdl), close_system(mdl, 0); end
load_system(fullfile(here, [mdl '.slx']));
try
    slbuild(mdl);
    src = fullfile(out, [mdl '_ert_rtw']);
    dst = fullfile(here, '生成代码');
    if ~isfolder(dst), mkdir(dst); end
    f = [dir(fullfile(src, '*.c')); dir(fullfile(src, '*.h'))];
    for k = 1:numel(f)
        copyfile(fullfile(src, f(k).name), dst);
    end
    fprintf('\n代码在：%s\n复制了 %d 个 .c / .h 到：%s\n', src, numel(f), dst);
catch e
    fprintf(2, '生成代码失败：%s\n', e.message);
end
close_system(mdl, 0);
% 恢复仿真用的参数和缓存文件夹
assignin('base', 'EP', endfire_params());
Simulink.fileGenControl('set', 'CodeGenFolder', old.CodeGenFolder, 'CacheFolder', old.CacheFolder);
endfire_setup();
