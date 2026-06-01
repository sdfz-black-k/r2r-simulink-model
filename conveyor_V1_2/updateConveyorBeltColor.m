function beltObject = updateConveyorBeltColor(beltObject, beltTensions, tensionRange, colorUb, colorLb, colorErr)
% updateConveyorBeltColor - 更新料带颜色
%
% 语法: beltObject = updateConveyorBeltMarkers(..., pathCoords, pathCumLength)
%
% 输入:
%   beltObject   - 料带对象。
%   beltTensions - 料带张力
%   tensionRange - 色带张力范围
%   colorUb      - 上限值颜色
%   colorLb      - 下限值颜色
%   colorErr     - 错误值颜色
%
% 输出:
%   beltObject - 更新了颜色的料带对象。

for i = 1:length(beltObject)
    if beltTensions(i) > tensionRange(2) || beltTensions(i) < tensionRange(1)
        beltObject(i).handle.Color = colorErr;
    else
        k = (colorUb - colorLb) / diff(tensionRange);
        beltObject(i).handle.Color = k * (beltTensions(i) - tensionRange(1)) + colorLb;
    end
end
end