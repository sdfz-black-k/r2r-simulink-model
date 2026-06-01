function conveyorObject = updateConveyor(conveyorObject, wheelVelocities, beltVelocity, dt, ...
    beltTensions, tensionRange, colorUb, colorLb, colorErr)
    % 更新轮子的旋转
    conveyorObject.wheels = updateConveyorWheels(conveyorObject.wheels, ...
        wheelVelocities, dt);

    % 更新料带颜色
    conveyorObject.belts = updateConveyorBeltColor(conveyorObject.belts, ...
        beltTensions, tensionRange, colorUb, colorLb, colorErr);
    
    % 更新皮带标记点的位置
    conveyorObject.markers = updateConveyorBeltMarkers(conveyorObject.markers, ...
        beltVelocity, dt, conveyorObject.beltCoords, conveyorObject.beltCumLength);
    
end