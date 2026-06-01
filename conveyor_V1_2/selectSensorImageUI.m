function selectedPath = selectSensorImageUI()
% selectSensorImageUI - 创建一个UI窗口来显示并选择图片
%
% Syntax: selectedPath = selectSensorImageUI(imagePaths)
%
% Inputs:
%    imagePaths - 一个包含图片完整路径的 cell 数组
%
% Outputs:
%    selectedPath - 用户选择的图片的完整路径。如果用户关闭窗口则为空字符串。

imagePaths = scan_sensor_images();
% 如果没有找到图片，则显示警告并提前返回
if isempty(imagePaths)
    uialert(missing, '没有找到图片', '错误', 'Icon', 'error');
    selectedPath = '';
    return;
end

numImages = numel(imagePaths);

% --- 1. 动态计算网格布局和窗口大小 ---
% 目标：行数尽可能等于列数，优先确定列数
numCols = ceil(sqrt(numImages));
numRows = ceil(numImages / numCols);

% 定义每个图片单元格的大小和间距
imageWidth = 150;
imageHeight = 150;
padding = 15;
spacing = 10;

% 根据网格和单元格大小计算窗口的尺寸
figWidth = numCols * imageWidth + (numCols - 1) * spacing + 2 * padding;
figHeight = numRows * imageHeight + (numRows - 1) * spacing + 2 * padding;

% --- 2. 创建 UIFollow 和网格布局 ---
fig = uifigure('Name', '选择传感器图片', ...
    'Position', [100 100 figWidth figHeight], ...
    'Visible', 'off', ... % 先隐藏，防止闪烁
    'Tag', ''); % 初始化Tag为空

% 将窗口居中显示
movegui(fig, 'center');

gl = uigridlayout(fig, [numRows, numCols]);
gl.Padding = [padding padding padding padding];
gl.RowSpacing = spacing;
gl.ColumnSpacing = spacing;

% --- 3. 循环创建并显示图片 ---
for k = 1:numImages
    try
        % 创建uiimage组件
        img = uiimage(gl);
        img.ImageSource = imagePaths{k};
        img.ScaleMethod = 'fit'; % 缩放以适应组件大小
        img.Layout.Row = ceil(k / numCols);
        img.Layout.Column = mod(k-1, numCols) + 1;

        % 为每个图片设置点击回调
        % 使用匿名函数来传递额外的参数（fig句柄和当前图片路径）
        img.ImageClickedFcn = @(src, event) imageClickedCallback(fig, imagePaths{k});

        % 添加工具提示，显示文件名
        [~, fname, fext] = fileparts(imagePaths{k});
        img.Tooltip = [fname, fext];

    catch ME
        % 如果某个图片加载失败，显示一个错误标志
        ax = uiaxes(gl);
        ax.Layout.Row = ceil(k / numCols);
        ax.Layout.Column = mod(k-1, numCols) + 1;
        text(ax, 0.5, 0.5, '加载失败', 'HorizontalAlignment', 'center');
        ax.XTick = []; ax.YTick = [];
        warning('无法加载图片: %s. 错误: %s', imagePaths{k}, ME.message);
    end
end

% --- 4. 显示窗口并等待用户操作 ---
fig.Visible = 'on';
uiwait(fig); % 暂停执行，直到uiresume被调用或窗口关闭

% --- 5. 获取结果并清理 ---
if isvalid(fig)
    % 如果窗口仍然有效（即没有被强制关闭），获取Tag中的路径
    selectedPath = fig.Tag;
    delete(fig); % 关闭并删除窗口
else
    % 如果窗口被用户点击'X'关闭了，isvalid会是false
    selectedPath = '';
end
end

% --- 回调函数定义 ---
function imageClickedCallback(fig, path)
% 当图片被点击时执行此函数

% 1. 将选择的路径赋值给figure的Tag属性
fig.Tag = path;

% 2. 恢复主程序的执行
uiresume(fig);
end

function fullFilePaths = scan_sensor_images()
% 1. 定义目标文件夹和支持的图片扩展名
folderPath = 'SensorImages';
imageExtensions = {'*.jpg', '*.jpeg', '*.png'};

% 检查文件夹是否存在
if ~isfolder(folderPath)
    error('文件夹 "%s" 不存在。', folderPath);
end

% 2. 初始化一个空的结构体数组来存储所有图片文件信息
sensorImageFiles = [];

% 3. 循环遍历每种扩展名，获取文件列表并合并
for i = 1:length(imageExtensions)
    % 使用 fullfile 构建搜索模式，这是跨平台的最佳实践
    searchPattern = fullfile(folderPath, imageExtensions{i});

    % 获取当前扩展名的文件列表
    files = dir(searchPattern);

    % 将找到的文件信息追加到总列表中
    sensorImageFiles = [sensorImageFiles; files];
end

% 4. 从文件信息结构体中提取并构建完整路径名
if isempty(sensorImageFiles)
    error('在指定文件夹中未找到任何图片文件。');
else
    numFiles = length(sensorImageFiles);
    fullFilePaths = cell(numFiles, 1); % 预分配 cell 数组以提高效率

    for k = 1:numFiles
        % 使用 fullfile 将文件夹路径和文件名安全地拼接起来
        fullFilePaths{k} = fullfile(sensorImageFiles(k).folder, sensorImageFiles(k).name);
    end
end
end