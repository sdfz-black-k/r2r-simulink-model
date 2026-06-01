function markerObject = updateConveyorBeltMarkers(markerObject, velocity, dt, pathCoords, pathCumLength)
% updateConveyorBeltMarkers - 更新动画标记点的位置
%
% 语法: markerObject = updateConveyorBeltMarkers(..., pathCoords, pathCumLength)
%
% 输入:
%   markerObject   - 标记点对象。
%   velocity       - 传送带的线速度。
%   dt             - 动画的时间步长。
%   pathCoords     - 原始的路径坐标矩阵。
%   pathCumLength  - 累积路径长度向量。
%
% 输出:
%   markerObject - 更新了位置状态的标记点对象。

% --- 1. 计算新的位置 ---
distance_step = velocity * dt;
new_distances = markerObject.currentDistances + distance_step;
new_distances = mod(new_distances, markerObject.pathTotalLength);

% --- 2. 更新图形 ---
% 使用累积长度作为自变量进行插值
new_x = interp1(pathCumLength, pathCoords(:,1), new_distances, 'linear');
new_y = interp1(pathCumLength, pathCoords(:,2), new_distances, 'linear');

set(markerObject.handles, 'XData', new_x, 'YData', new_y);

% --- 3. 更新并返回状态 ---
markerObject.currentDistances = new_distances;
end