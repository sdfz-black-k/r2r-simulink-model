function conveyorObject = drawConveyor(wheel_defs, ax, callbackWheel, callbackBelt)
cla(ax);
% --- 1. 创建轮子对象数组 ---
if ~exist('callbackWheel', 'var')
    callbackWheel = [];
end
if ~exist('callbackBelt', 'var')
    callbackBelt = [];
end
wheels = drawConveyorWheels(wheel_defs, ax, callbackWheel);

% --- 2. 绘制传送带并获取路径数据 ---
belt_width = 3;
[belts, beltCoords, beltCumLength] = drawConveyorBelts(wheels, belt_width, ax, callbackBelt);
axis(ax, 'padded');
axis(ax, 'equal')
% --- 3. 初始化动画标记点 ---
num_markers = 50;
markers = drawConveyorBeltMarkers(ax, num_markers, beltCoords, beltCumLength);

hold(ax, 'on');
h_drive = patch(ax, NaN, NaN, [0, 168, 107]/255);
h_reel  = patch(ax, NaN, NaN, [217, 83, 25]/255);
h_idle  = patch(ax, NaN, NaN, [0, 114, 189]/255);
h_belt  = plot(ax, NaN, NaN, 'Color', '#333333', 'LineWidth', belt_width);
legend(ax, [h_drive, h_reel, h_idle, h_belt], {'主动辊', '收放卷', '惰辊', '料带'}, ...
       'Location', 'eastoutside', 'FontSize', 10);
hold(ax, 'off');

% --- 4. 返回对象结构体 ---
conveyorObject.wheels       = wheels;
conveyorObject.belts        = belts;
conveyorObject.beltCoords   = beltCoords;
conveyorObject.beltCumLength= beltCumLength;
conveyorObject.markers      = markers;

end