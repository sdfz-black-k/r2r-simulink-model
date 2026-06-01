function wheelObjects = updateConveyorWheels(wheelObjects, velocities_mps, dt)
% updateConveyorWheels - 根据各自的角速度更新所有轮子的旋转角度
%
% 语法: wheelObjects = updateConveyorWheels(wheelObjects, angularVelocities_dps, dt)
%
% 输入:
%   wheelObjects          - 由 drawConveyorWheels 创建的轮子对象数组。
%   velocities_mps        - 1xN 向量，每个轮子的线速度 (单位: 米/秒)。
%   dt                    - 动画的时间步长 (单位: 秒)。
%
% 输出:
%   wheelObjects - 更新了旋转角度和图形的轮子对象数组。

num_wheels = length(wheelObjects);
angularVelocities_dps = rad2deg(velocities_mps ./ [wheelObjects.radius]') ...
    .* [wheelObjects.direction]';

% --- 循环更新每个轮子 ---
for i = 1:num_wheels
    % (a) 计算当前步长的角度变化量
    delta_angle_deg = -angularVelocities_dps(i) * dt;
    
    % 如果没有旋转，则跳过以提高效率
    if delta_angle_deg == 0
        continue;
    end
    
    % (b) 计算新的绝对角度
    wheel = wheelObjects(i);
    new_angle_deg = wheel.current_angle_deg + delta_angle_deg;
    
    % (c) 创建新的旋转矩阵
    angle_rad = deg2rad(new_angle_deg);
    R = [cos(angle_rad), -sin(angle_rad);
         sin(angle_rad), cos(angle_rad)];
         
    % (d) 更新所有可旋转组件的顶点数据
    % 外圈
    rim_verts_rotated = wheel.verts_unrotated.rim * R';
    rim_verts_final = rim_verts_rotated + wheel.center;
    set(wheel.handles.rim, 'XData', rim_verts_final(:,1), 'YData', rim_verts_final(:,2));
    
    % 辐条
    numSpokes = length(wheel.handles.spokes);
    for k = 1:numSpokes
        spoke_verts_rotated = wheel.verts_unrotated.spokes{k} * R';
        spoke_verts_final = spoke_verts_rotated + wheel.center;
        set(wheel.handles.spokes(k), 'XData', spoke_verts_final(:,1), 'YData', spoke_verts_final(:,2));
    end
    
    % 中心毂
    hub_verts_rotated = wheel.verts_unrotated.hub * R';
    hub_verts_final = hub_verts_rotated + wheel.center;
    set(wheel.handles.hub, 'XData', hub_verts_final(:,1), 'YData', hub_verts_final(:,2));
    
    % (e) 更新对象的状态
    wheelObjects(i).current_angle_deg = new_angle_deg;
end

end