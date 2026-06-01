function wheelObjects = drawConveyorWheels(wheelDefs, ax, customCallback)
% drawConveyorWheels - 绘制所有传动轮并返回其对象数组
%
% 语法: wheelObjects = drawConveyorWheels(wheelDefs, ax)
%
%   该函数根据一个定义列表来创建所有传动轮，为每个轮子的所有
%   图形组件添加点击回调，并返回一个包含所有轮子详细信息的
%   结构体数组。
%
% 输入:
%   wheelDefs  - Nx5 cell 数组，每行定义一个轮子：
%                {index, center, radius, type, direction}
%   ax         - 绘图的目标坐标区句柄。
%   customCallback- 回调函数句柄
%
% 输出:
%   wheelObjects - 1xN 结构体数组，每个元素代表一个轮子。

% --- 1. 初始化 ---
num_wheels = size(wheelDefs, 1);
wheelObjects(1:num_wheels) = struct('index', [], 'center', [], 'radius', [], 'type', [], ...
    'direction', [], 'current_angle_deg', [], 'handles', [], 'verts_unrotated', []);

% --- 2. 循环绘制每个轮子 ---
hold(ax, 'on');
for i = 1:num_wheels
    % (a) 从定义中提取参数
    index = wheelDefs{i, 1};
    center = wheelDefs{i, 2};
    radius = wheelDefs{i, 3};
    type = wheelDefs{i, 4};
    direction = wheelDefs{i, 5};
    angle = 0; % 所有轮子初始角度都为0

    % (b) 根据类型选择颜色
    switch type
        case 1, base_color_rgb = [0, 114, 189] / 255; % 惰辊 (蓝色)
        case 2, base_color_rgb = [0, 168, 107] / 255; % 主动辊 (绿色)
        case 3, base_color_rgb = [217, 83, 25] / 255; % 收放卷 (红色)
        otherwise, base_color_rgb = [0.5, 0.5, 0.5];
    end
    colors.spoke = base_color_rgb;
    colors.rim = base_color_rgb * 0.6;
    colors.hub = '#666666';
    colors.pin = '#D3D3D3';

    % (c) 计算几何顶点模板
    proportions.rimWidth = 0.20;
    proportions.hubRadius = 0.25;
    proportions.numSpokes = 6;
    innerRadius = radius * (1 - proportions.rimWidth);
    hubRadius = radius * proportions.hubRadius;
    numSpokes = proportions.numSpokes;
    
    verts = struct();
    theta = linspace(0, 2*pi, 100)';
    verts.rim = [radius*cos(theta), radius*sin(theta); flipud(innerRadius*cos(theta)), flipud(innerRadius*sin(theta))];
    verts.spokes = cell(1, numSpokes);
    spokeAngleStep = 360 / numSpokes;
    spokeWidthAngle = 20;
    for k = 1:numSpokes
        a1=deg2rad((k-1)*spokeAngleStep - spokeWidthAngle/2);
        a2=deg2rad((k-1)*spokeAngleStep + spokeWidthAngle/2);
        v1=[hubRadius*cos(a1),hubRadius*sin(a1)];
        v2=[innerRadius*cos(a1),innerRadius*sin(a1)];
        v3=[innerRadius*cos(a2),innerRadius*sin(a2)];
        v4=[hubRadius*cos(a2),hubRadius*sin(a2)];
        verts.spokes{k} = [v1; v2; v3; v4];
    end
    theta_hub = linspace(0, 2*pi, 50)';
    verts.hub = [hubRadius * cos(theta_hub), hubRadius * sin(theta_hub)];
    verts.pin = (hubRadius*0.5) * [cos(theta_hub), sin(theta_hub)];

    % (d) 绘制轮子组件
    handles = struct();
    handles.rim = patch(ax, 'XData', verts.rim(:,1)+center(1), 'YData', verts.rim(:,2)+center(2), 'FaceColor', colors.rim, 'EdgeColor', 'none');
    handles.spokes = gobjects(1, numSpokes);
    for k = 1:numSpokes
        spoke_verts = verts.spokes{k} + center;
        handles.spokes(k) = patch(ax, 'XData', spoke_verts(:,1), 'YData', spoke_verts(:,2), 'FaceColor', colors.spoke, 'EdgeColor', 'none', 'FaceAlpha', 0.9);
    end
    handles.hub = patch(ax, 'XData', verts.hub(:,1)+center(1), 'YData', verts.hub(:,2)+center(2), 'FaceColor', colors.hub, 'EdgeColor', 'none');
    handles.pin = patch(ax, 'XData', verts.pin(:,1)+center(1), 'YData', verts.pin(:,2)+center(2), 'FaceColor', colors.pin, 'EdgeColor', '#808080');

    % (e) 为所有组件添加点击回调
    % 使用匿名函数来捕获当前轮子的序号 i
    if ~exist('customCallback', 'var')
        callbackFcn = @(src, evt) onWheelClick(src, evt, index);
    elseif isempty(customCallback)
        callbackFcn = @(src, evt) onWheelClick(src, evt, index);
    else
        callbackFcn = @(src, evt) customCallback(src, evt, i);
    end
    set(handles.rim, 'ButtonDownFcn', callbackFcn);
    set(handles.spokes, 'ButtonDownFcn', callbackFcn);
    set(handles.hub, 'ButtonDownFcn', callbackFcn);
    set(handles.pin, 'ButtonDownFcn', callbackFcn);
    
    % (f) 将所有信息存入输出结构体数组
    wheelObjects(i).index = index;
    wheelObjects(i).center = center;
    wheelObjects(i).radius = radius;
    wheelObjects(i).type = type;
    wheelObjects(i).direction = direction;
    wheelObjects(i).current_angle_deg = angle;
    wheelObjects(i).handles = handles;
    wheelObjects(i).verts_unrotated = verts;
end
hold(ax, 'off');
end

% -------------------------------------------------------------------------
%                            局部辅助函数
% -------------------------------------------------------------------------

function onWheelClick(~, ~, wheelIndex)
% onWheelClick - 当轮子组件被点击时执行的回调函数
%
%   此函数在命令行窗口打印出被点击轮子的序号。
%
% 输入:
%   wheelIndex - 被点击轮子在其定义数组中的行序号。
fprintf('点击了轮子 %d\n', wheelIndex);
end