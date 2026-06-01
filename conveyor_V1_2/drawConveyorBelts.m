function [beltSegments, pathCoords, pathCumLength] = drawConveyorBelts(wheelObjects, belt_thickness, ax, customCallback)
% drawConveyorBelts - 绘制传送带并返回线段对象、有序路径坐标和累积长度
%
% 语法: [beltSegments, pathCoords, pathCumLength] = drawConveyorBelts(...)
%
%   该函数按正确的物理顺序构建并绘制传送带路径。
%
% 输入:
%   wheelObjects   - 由 drawConveyorWheel 创建的轮子对象数组。
%   belt_thickness - 传送带的视觉厚度 (作为 plot 的 LineWidth)。
%   ax             - 绘图的目标坐标区句柄。
%   customCallback- 回调函数句柄
%
% 输出:
%   beltSegments   - 结构体数组，每个元素代表一个直线段。
%   pathCoords     - Nx2 矩阵，包含了按物理顺序排列的所有路径顶点坐标。
%   pathCumLength  - Nx1 向量，与 pathCoords 严格对应，存储了从起点到
%                    每个顶点的累积路径长度。

% --- 1. 初始化和参数设置 ---
num_wheels = length(wheelObjects);
if num_wheels < 2
    error('至少需要两个轮子才能绘制传送带。');
end

% 对于 N 个轮子的序列 (无论是开环还是闭环)，总有 N-1 个连接段。
num_segments = num_wheels - 1;

belt_color = '#333333';
num_arc_points = 50;
line_props = {'Color', belt_color, 'LineWidth', belt_thickness};

% --- 2. 预计算所有切点 ---
departure_points = cell(1, num_wheels);
arrival_points = cell(1, num_wheels);
for i = 1:num_segments
    C1 = wheelObjects(i).center;
    R1 = wheelObjects(i).radius;
    dir1 = wheelObjects(i).direction;
    C2 = wheelObjects(i+1).center;
    R2 = wheelObjects(i+1).radius;
    dir2 = wheelObjects(i+1).direction;
    
    [t1a, t2a, t1b, t2b] = findOuterTangents(C1, R1, C2, R2);
    [t1c, t2c, t1d, t2d] = findInnerTangents(C1, R1, C2, R2);
    
    if dir1 == 1 && dir2 == 1
        departure_points{i} = t1b;
        arrival_points{i+1} = t2b;
    elseif dir1 == -1 && dir2 == -1
        departure_points{i} = t1a;
        arrival_points{i+1} = t2a;
    elseif dir1 == 1 && dir2 == -1
        departure_points{i} = t1d;
        arrival_points{i+1} = t2d;
    elseif dir1 == -1 && dir2 == 1
        departure_points{i} = t1c;
        arrival_points{i+1} = t2c;
    end
end

% --- 3. 按物理顺序构建路径并绘制 ---
hold(ax, 'on');

% 初始化用于构建输出的变量
pathCoordsCell = cell(1, num_segments * 2);
beltSegments(1:num_segments) = struct('handle',gobjects(1),'connectedWheels',[0,0],'force',0);
segment_count = 0;
path_part_count = 0;

% 主循环：按顺序遍历每个连接段 (直线 + 弧线)
for i = 1:num_segments
    % (a) 处理直线段
    p_depart = departure_points{i};
    p_arrive = arrival_points{i+1};
    
    if all(~isnan(p_depart)) && all(~isnan(p_arrive))
        segment_count = segment_count + 1;
        path_part_count = path_part_count + 1;
        
        % 绘制直线段并存储句柄和信息
        h_line = plot(ax, [p_depart(1), p_arrive(1)], [p_depart(2), p_arrive(2)], line_props{:});
        if ~exist('customCallback', 'var')
            callbackFcn = @(src, evt) onSegmentClick(src, evt, i,i+1);
        elseif isempty(customCallback)
            callbackFcn = @(src, evt) onSegmentClick(src, evt, i,i+1);
        else
            callbackFcn = @(src, evt) customCallback(src, evt, i);
        end
        h_line.ButtonDownFcn = callbackFcn;
        beltSegments(segment_count).handle = h_line;
        beltSegments(segment_count).connectedWheels = [wheelObjects(i).index, wheelObjects(i+1).index];
        
        % 将直线段的起点和终点坐标存入 cell (终点将在下个弧线中出现)
        pathCoordsCell{path_part_count} = p_depart;
    end
    
    % (b) 处理下一个轮子上的弧线段
    % 只有当轮子不是路径终点时，它上面才有出发点，才需要画弧
    if ~isempty(departure_points{i+1})
        path_part_count = path_part_count + 1;
        
        wheel = wheelObjects(i+1);
        vec_arrive = arrival_points{i+1} - wheel.center;
        angle_arrive = atan2(vec_arrive(2), vec_arrive(1));
        vec_depart = departure_points{i+1} - wheel.center;
        angle_depart = atan2(vec_depart(2), vec_depart(1));
        
        if wheel.direction == 1 
            if angle_depart > angle_arrive
                angle_depart = angle_depart - 2*pi;
            end
        else 
            if angle_depart < angle_arrive
                angle_depart = angle_depart + 2*pi;
            end
        end
        
        theta = linspace(angle_arrive, angle_depart, num_arc_points);
        arc_coords_x = wheel.center(1) + wheel.radius * cos(theta);
        arc_coords_y = wheel.center(2) + wheel.radius * sin(theta);
        
        % 绘制弧线
        plot(ax, arc_coords_x, arc_coords_y, line_props{:});
        
        % 存储弧线的坐标 (包含起点和终点)
        pathCoordsCell{path_part_count} = [arc_coords_x', arc_coords_y'];
    end
end
% 添加最后一个点
path_part_count = path_part_count + 1;
pathCoordsCell{path_part_count} = arrival_points{end};

% --- 4. 整合路径坐标和计算累积长度 ---
pathCoordsCell = pathCoordsCell(1:path_part_count);
pathCoords = vertcat(pathCoordsCell{:});

% 计算每两个连续点之间的距离
segment_diffs = diff(pathCoords, 1, 1);
segment_lengths = vecnorm(segment_diffs, 2, 2);

% 计算累积长度，现在它的长度将与 pathCoords 的行数一致
pathCumLength = [0; cumsum(segment_lengths)];

% 去掉重复的点
[pathCumLength, idxUnique] = unique(pathCumLength);
pathCoords = pathCoords(idxUnique, :);

% 清理未使用的预分配空间
beltSegments = beltSegments(1:segment_count);
hold(ax, 'off');
end


% -------------------------------------------------------------------------
%                            局部辅助函数
% -------------------------------------------------------------------------

function onSegmentClick(~, ~, startIndex, endIndex)
% onSegmentClick - 当传送带直线段被点击时执行的回调函数
%
%   此函数在命令行窗口打印出被点击线段所连接的两个轮子的序号。
%
% 输入:
%   (src, event) - MATLAB回调函数的标准输入参数，此处未使用。
%   startIndex   - 线段起点的轮子在 wheelObjects 数组中的索引。
%   endIndex     - 线段终点的轮子在 wheelObjects 数组中的索引。

fprintf('点击了连接 [轮子 %d] 和 [轮子 %d] 的传送带。\n', startIndex, endIndex);
end


function [T1_A, T2_A, T1_B, T2_B] = findOuterTangents(C1, R1, C2, R2)
% findOuterTangents - 计算两个圆的外公切线切点
d = norm(C2-C1);
if d <= abs(R1-R2) + 1e-6
    T1_A=NaN(1,2); T2_A=T1_A; T1_B=T1_A; T2_B=T1_A;
    return;
end
gamma = atan2(C2(2)-C1(2), C2(1)-C1(1));
beta = acos((R1-R2)/d);
T1_A = C1 + R1*[cos(gamma-beta), sin(gamma-beta)];
T2_A = C2 + R2*[cos(gamma-beta), sin(gamma-beta)];
T1_B = C1 + R1*[cos(gamma+beta), sin(gamma+beta)];
T2_B = C2 + R2*[cos(gamma+beta), sin(gamma+beta)];
end

function [T1_C, T2_C, T1_D, T2_D] = findInnerTangents(C1, R1, C2, R2)
% findInnerTangents - 计算两个圆的内公切线切点
d = norm(C2-C1);
if d <= R1+R2 + 1e-6
    T1_C=NaN(1,2); T2_C=T1_C; T1_D=T1_C; T2_D=T1_C;
    return;
end
gamma = atan2(C2(2)-C1(2), C2(1)-C1(1));
beta = acos((R1+R2)/d);
T1_C = C1 + R1*[cos(gamma-beta), sin(gamma-beta)];
T2_C = C2 + R2*[cos(gamma-beta+pi), sin(gamma-beta+pi)];
T1_D = C1 + R1*[cos(gamma+beta), sin(gamma+beta)];
T2_D = C2 + R2*[cos(gamma+beta-pi), sin(gamma+beta-pi)];
end