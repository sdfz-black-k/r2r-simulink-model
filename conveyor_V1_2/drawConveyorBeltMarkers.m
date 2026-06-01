function markerObject = drawConveyorBeltMarkers(ax, num_markers, pathCoords, pathCumLength)
% drawConveyorBeltMarkers - 初始化沿传送带路径运动的动画标记点
%
% 语法: markerObject = drawConveyorBeltMarkers(ax, num_markers, pathCoords, pathCumLength)
%
% 输入:
%   ax             - 绘图的目标坐标区句柄。
%   num_markers    - 要创建的标记点的数量。
%   pathCoords     - 完整的路径坐标矩阵。
%   pathCumLength  - 与 pathCoords 对应的累积路径长度向量。
%
% 输出:
%   markerObject - 包含标记点状态和信息的结构体。
hold(ax, 'on');

% --- 1. 存储路径几何信息 ---
markerObject.pathCumLength = pathCumLength;
markerObject.pathTotalLength = pathCumLength(end);

% --- 2. 计算标记点的初始位置 ---
initial_distances = linspace(0, markerObject.pathTotalLength, num_markers + 1);
initial_distances = initial_distances(1:end-1);
markerObject.currentDistances = initial_distances(:);

% --- 3. 绘制初始标记点 ---
% 使用累积长度作为自变量进行插值，确保其单调性
initial_x = interp1(pathCumLength, pathCoords(:,1), initial_distances, 'linear');
initial_y = interp1(pathCumLength, pathCoords(:,2), initial_distances, 'linear');

markerObject.handles = plot(ax, initial_x, initial_y, ...
    'o', 'MarkerFaceColor', 'w', 'MarkerEdgeColor', 'k', 'MarkerSize', 3);
    
uistack(markerObject.handles, 'top');

hold(ax, 'off');
end