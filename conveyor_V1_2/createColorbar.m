function cb = createColorbar(ax, tensorRange)
start_color_rgb = [0.2,0.2,0.2];
end_color_rgb = [0.75,0,0];% 应用我们自定义的颜色图
num_colors = 256;
% 使用 linspace 为 R, G, B 三个通道独立地创建线性插值
r_interp = linspace(start_color_rgb(1), end_color_rgb(1), num_colors);
g_interp = linspace(start_color_rgb(2), end_color_rgb(2), num_colors);
b_interp = linspace(start_color_rgb(3), end_color_rgb(3), num_colors);
% 将三个颜色通道合并成一个 N x 3 的 colormap 矩阵
custom_colormap = [r_interp', g_interp', b_interp'];
colormap(ax, custom_colormap);

% 设置颜色轴的值范围为 [0, 5]
% 这会告诉 MATLAB 将 0 映射到 colormap 的起始色，将 5 映射到结束色
caxis(ax, tensorRange);

% 创建 colorbar 对象并获取其句柄
cb = colorbar(ax);

% 设置 colorbar 的标签
cb.Label.String = '张力范围 (N)';
cb.Label.FontSize = 10;

% 为Colorbar设置点击回调
cb.ButtonDownFcn = @(src, event) openRangeDialog(ax);

% (可选) 调整标签与 colorbar 的间距
% cb.Label.Position(2) = cb.Label.Position(2) - 2; % 向下微调

end

function openRangeDialog(ax)
% 回调函数：打开一个自定义的 uifigure 对话框来设置颜色范围 (使用绝对定位)

% --- 3a. 获取当前范围和父窗口位置 (不变) ---
currentLimits = caxis(ax);
parentFig = ancestor(ax, 'figure');
parentPos = parentFig.Position;

% --- 3b. 创建并配置 uifigure 对话框 ---
dlgWidth = 250;
dlgHeight = 125; % 布局更紧凑，高度可以减小

dlgX = parentPos(1) + (parentPos(3) - dlgWidth)/2;
dlgY = parentPos(2) + (parentPos(4) - dlgHeight)/2;

dlg = uifigure('Name', '设置张力范围', ...
    'Position', [dlgX, dlgY, dlgWidth, dlgHeight], ...
    'CloseRequestFcn', @(src, event) cancelCallback(src), ...
    'UserData', struct('Action', 'Cancel', 'Limits', []), ...
    'Resize', 'off'); % 禁止调整大小，保持布局稳定

% --- 3c. 在对话框中手动布局UI组件 ---

% 定义布局参数
margin = 15;      % 边距
labelWidth = 80;  % 标签宽度
editHeight = 22;  % 编辑框和按钮高度
spacing = 10;     % 组件间距

% -- 布局最大值行 --
% 从上往下布局，y=0 是窗口底部
yPos = dlgHeight - margin - editHeight;
uilabel(dlg, 'Text', '上限值 (N)：', ...
    'Position', [margin, yPos, labelWidth, editHeight]);

maxEdit = uieditfield(dlg, 'numeric', ...
    'Value', currentLimits(2), ...
    'Position', [margin + labelWidth, yPos, dlgWidth - 2*margin - labelWidth, editHeight]);

% -- 布局最小值行 --
yPos = yPos - editHeight - spacing;
uilabel(dlg, 'Text', '下限值 (N)：', ...
    'Position', [margin, yPos, labelWidth, editHeight]);

minEdit = uieditfield(dlg, 'numeric', ...
    'Value', currentLimits(1), ...
    'Position', [margin + labelWidth, yPos, dlgWidth - 2*margin - labelWidth, editHeight]);

% -- 布局按钮行 --
buttonWidth = (dlgWidth - 2*margin - spacing) / 2; % 计算按钮宽度以使其平分空间
yPos = margin; % 按钮放在最下面

okBtn = uibutton(dlg, 'Text', '确定', ...
    'Position', [margin, yPos, buttonWidth, editHeight], ...
    'ButtonPushedFcn', @(src, event) okCallback(dlg, minEdit, maxEdit));

cancelBtn = uibutton(dlg, 'Text', '取消', ...
    'Position', [margin + buttonWidth + spacing, yPos, buttonWidth, editHeight], ...
    'ButtonPushedFcn', @(src, event) cancelCallback(dlg));

% --- 3d. 等待用户操作 (不变) ---
uiwait(dlg);

% --- 3e. 处理返回结果 (不变) ---
if isvalid(dlg)
    result = dlg.UserData;
    delete(dlg);
else
    result.Action = 'Cancel';
end

if strcmp(result.Action, 'OK')
    newLimits = result.Limits;
    caxis(ax, newLimits);
end
end

% --- 对话框的回调函数 (与上一版完全相同) ---
function okCallback(dlg, minEdit, maxEdit)
newMin = minEdit.Value;
newMax = maxEdit.Value;

if isnan(newMin) || isnan(newMax)
    uialert(dlg, '输入无效，请输入数字。', '输入错误');
    return;
end

if newMin >= newMax
    uialert(dlg, '最小值必须小于最大值。', '范围错误');
    return;
end

dlg.UserData.Action = 'OK';
dlg.UserData.Limits = [newMin, newMax];
uiresume(dlg);
end

function cancelCallback(dlg)
dlg.UserData.Action = 'Cancel';
uiresume(dlg);
end