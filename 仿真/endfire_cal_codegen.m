%% endfire_cal_codegen.m —— 把出厂校准（endfire_cal + endfire_cal_combine）生成 STM32H743 用的 C 代码
% 用 MATLAB Coder + Embedded Coder，目标 ARM Cortex-M，每次输入 96 个样本（1 ms @ 96 kHz）。
% 代码生成到纯英文路径 %USERPROFILE%\endfire_codegen\cal，再复制一份到本文件夹的“生成代码/校准”。
%
% 固件里怎么用（设计参考 §24）：
%   第一次测量（麦头正对手机）：
%     endfire_cal(A, B, true, ...) 清零一次；之后每 1 ms：endfire_cal(A, B, false, &done, &g1, &t1, &s1, info)
%     done 变成 true 后记下 g1、t1、s1
%   第二次测量（麦头转 180°）：同上，得到 g2、t2、s2
%   endfire_cal_combine(g1, t1, g2, t2, &gain_dB, &dt_us, &m, &status)
%   s1、s2、status 都是 0 才算成功：把 gain_dB、dt_us 存进 Flash，平时作为 endfire_dsp 的 cal_gain_dB、cal_dt_us
%   函数的确切参数形式以生成的 endfire_cal.h / endfire_cal_combine.h 为准。

here = fileparts(mfilename('fullpath'));
addpath(here);
EP = endfire_params('codegen');
out = fullfile(getenv('USERPROFILE'), 'endfire_codegen', 'cal');
cfg = coder.config('lib', 'ecoder', true);
cfg.HardwareImplementation.ProdHWDeviceType = 'ARM Compatible->ARM Cortex-M';
cfg.HardwareImplementation.TargetHWDeviceType = 'ARM Compatible->ARM Cortex-M';
cfg.TargetLang = 'C';
cfg.GenCodeOnly = true;
cfg.GenerateReport = true;
cfg.LaunchReport = false;
cfg.EnableDynamicMemoryAllocation = false;
cfg.SupportNonFinite = false;
cfg.StackUsageMax = 4096;                       % 大数组（FFT 缓冲 32 KB）放静态内存，不占栈；CubeMX 默认栈只有 1 KB
frm = coder.typeof(single(0), [EP.frame 1]);
% 本项目路径有中文，编译器会拒绝。先把两个 .m 复制到纯英文的临时文件夹，在那里生成。
src = fullfile(tempdir, 'endfire_cal_src');
if ~isfolder(src), mkdir(src); end
copyfile(fullfile(here, 'endfire_cal.m'), src);
copyfile(fullfile(here, 'endfire_cal_combine.m'), src);
old = cd(src);
try
    codegen('-config', cfg, '-d', out, ...
        'endfire_cal', '-args', {frm, frm, false, coder.Constant(EP)}, ...
        'endfire_cal_combine', '-args', {single(0), single(0), single(0), single(0), coder.Constant(EP)}, ...
        '-o', 'endfire_cal');
catch err
    cd(old);
    rethrow(err);
end
cd(old);
dst = fullfile(here, '生成代码', '校准');
if ~isfolder(dst), mkdir(dst); end
f = [dir(fullfile(out, '*.c')); dir(fullfile(out, '*.h'))];
for k = 1:numel(f)
    copyfile(fullfile(out, f(k).name), dst);
end
fprintf('\n代码在：%s\n复制了 %d 个 .c / .h 到：%s\n', out, numel(f), dst);

