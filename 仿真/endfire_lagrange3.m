function [h, M] = endfire_lagrange3(D)
%ENDFIRE_LAGRANGE3  三阶拉格朗日分数延时：总延时 D 样本 = 整数 M + 4 个系数 h 的延时。
%   y[n] = h(1)·x[n−M] + h(2)·x[n−M−1] + h(3)·x[n−M−2] + h(4)·x[n−M−3]
%   分数部分放在最准的 [1, 2) 区间。Simulink 模型和 endfire_chain.m 都用它（可生成代码）。
%#codegen
M = floor(D) - 1;
Dp = D - M;
h = zeros(1, 4);
for k = 0:3
    p = 1;
    for j = 0:3
        if j ~= k
            p = p * (Dp - j) / (k - j);
        end
    end
    h(k + 1) = p;
end
end
