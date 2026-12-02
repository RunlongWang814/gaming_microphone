function endfire_setup(target)
%ENDFIRE_SETUP  打开、仿真 Simulink 模型前的准备。模型的回调会自动调用，一般不用手动运行。
%   endfire_setup()          加路径、设缓存文件夹，基础工作区里没有参数 EP 时建一个（仿真用）
%   endfire_setup('scene')   测试台仿真开始时调用：保证 EP 是 13 路仿真参数，并准备声场信号 EP_sceneA / EP_sceneB
%
%   缓存放到纯英文的临时文件夹：本项目路径里有中文，编译器和生成代码有时会出问题。
if nargin < 1, target = 'sim'; end
here = fileparts(mfilename('fullpath'));
if ~any(strcmpi(strsplit(path, pathsep), here))
    addpath(here);
end
cache = fullfile(tempdir, 'endfire_slprj');
if ~isfolder(cache), mkdir(cache); end
cfg = Simulink.fileGenControl('getConfig');
if any(double(char(cfg.CacheFolder)) > 127) || any(double(char(cfg.CodeGenFolder)) > 127)
    % 只在缓存还指向中文路径时才改；endfire_codegen 设好的英文输出文件夹不动
    Simulink.fileGenControl('set', 'CacheFolder', cache, 'CodeGenFolder', cache, 'createDir', true);
end

hasEP = evalin('base', 'exist(''EP'', ''var'') == 1');
if hasEP
    EP = evalin('base', 'EP');
    hasEP = isstruct(EP) && isfield(EP, 'shelf') && isfield(EP, 'nch');
end
if ~hasEP || (strcmp(target, 'scene') && EP.nch ~= 13)
    EP = endfire_params();
    assignin('base', 'EP', EP);
end
if strcmp(target, 'scene')
    ok = evalin('base', 'exist(''EP_sceneA'', ''var'') == 1');
    if ok
        A = evalin('base', 'EP_sceneA');
        ok = isequal(size(A), [EP.sceneN, numel(EP.angles)]);
    end
    if ~ok
        [A, B] = endfire_scene(EP);
        assignin('base', 'EP_sceneA', A);
        assignin('base', 'EP_sceneB', B);
    end
end
end
