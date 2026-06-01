classdef GuiSimLinker < handle
    %关联GUI界面与仿真模型，实现仿真输入输出的实时交互

    %% 普通属性
    properties
        Model           % 模型名称
        InstanceName    % 实例名，用于base工作区变量
        OutList         % 输出信号列表
        SimOutput       % 仿真输出数据
        UpdatePeriod    % 更新周期，s
    end

    %% 隐藏属性
    properties (Hidden)
        UpdateTimer     % 更新定时器
        UpdateFcn       % 更新回调函数句柄
        InitFcn         % 初始化仿真回调函数句柄
        StopFcn         % 停止仿真回调函数句柄
        PauseFcn        % 暂停仿真回调函数句柄
        ContinueFcn     % 继续仿真回调函数句柄
    end

    %% 公共方法
    methods
        function obj = GuiSimLinker(model, varargin)
            % 构造函数，创建类实例
            % 输入:
            %   model: (char/string) Simulink模型文件的名称（不含.slx扩展名）
            %   varargin: 可选参数对，支持:
            %       'UpdatePeriod': (double) GUI更新周期 (s), 默认 1.0
            %       'UpdateFcn': (function_handle) 定时器更新回调函数, 默认 []
            %       'InitFcn': (function_handle) 仿真初始化回调函数, 默认 []
            %       'StopFcn': (function_handle) 仿真停止回调函数, 默认 []

            % 解析输入
            p = inputParser;
            % 解析固定输入
            addRequired(p, 'model', @(x) isstring(x) || ischar(x))
            % 解析可选输入

            % 解析参数输入（名值对参数）
            % 输出刷新周期
            addParameter(p, 'UpdatePeriod', 1.0, @(x) isnumeric(x));
            % 刷新回调函数
            addParameter(p, 'UpdateFcn', [], @(x) isa(x, 'function_handle'));
            % 初始化仿真回调函数
            addParameter(p, 'InitFcn', [], @(x) isa(x, 'function_handle'));
            % 停止仿真回调函数
            addParameter(p, 'StopFcn', [], @(x) isa(x, 'function_handle'));
            % 暂停仿真回调函数
            addParameter(p, 'PauseFcn', [], @(x) isa(x, 'function_handle'));
            % 继续仿真回调函数
            addParameter(p, 'ContinueFcn', [], @(x) isa(x, 'function_handle'));

            % 解析
            parse(p, model, varargin{:});

            % 获取输入变量
            obj.Model       = p.Results.model;
            obj.UpdatePeriod= p.Results.UpdatePeriod;
            obj.UpdateFcn   = p.Results.UpdateFcn;
            obj.InitFcn     = p.Results.InitFcn;
            obj.StopFcn     = p.Results.StopFcn;
            obj.PauseFcn    = p.Results.PauseFcn;
            obj.ContinueFcn = p.Results.ContinueFcn;

            if bdIsLoaded(obj.Model)
                % 模型已加载
                % 先停止可能正在运行的该模型
                if strcmp(get_param(obj.Model, 'SimulationStatus'), 'running')
                    set_param(obj.Model, 'SimulationCommand', 'stop');
                end
            else
                % 模型尚未加载，则加载模型
                load_system(obj.Model);
            end

            % 初始化属性
            obj.OutList = {};
            % 定义实例名
            obj.InstanceName = ['linker_', matlab.lang.makeValidName(obj.Model)];

            % 初始化定时器
            obj.UpdateTimer = timer;
            obj.UpdateTimer.Period = obj.UpdatePeriod;
            obj.UpdateTimer.ExecutionMode = 'fixedSpacing';
            obj.UpdateTimer.TimerFcn = @(~, ~) obj.update_callback;
        end

        function delete(obj)
            % 销毁函数

            % 尝试停止刷新定时器
            try 
                stop(obj.UpdateTimer); 
                delete(obj.UpdateTimer);
            catch
            end
            % 尝试停止仿真
            try obj.stop_simulation(); catch, end
            try
                % 尝试等待仿真停止后关闭模型
                if bdIsLoaded(obj.Model)
                    timeout = 10; % 等待10秒
                    startTime = tic;
                    % 等待仿真停止，或者直到超时
                    while ~strcmp(get_param(obj.Model, 'SimulationStatus'), 'stopped') ...
                            && toc(startTime) < timeout
                        pause(0.1); % 避免CPU占用过高，并给仿真时间响应
                    end
                    % 再次检查状态，如果不是stopped，可能需要警告或强制关闭
                    if strcmp(get_param(obj.Model, 'SimulationStatus'), 'stopped')
                        close_system(obj.Model, 0);
                    else
                        warning('GuiSimLinker:ModelCloseTimeout', '模型 %s 未能在超时时间内停止，可能未关闭。', obj.Model);
                    end
                end
            catch
            end
            % 删除base工作区实例
            evalin("base", sprintf('clear(''%s'');', obj.InstanceName));
        end
        
        function set_update_period(obj, updatePeriod)
            % 设置输出更新周期
            % 输入：
            %   updatePeriod: (double) 输出动作的更新周期，s
            obj.UpdatePeriod = updatePeriod;
            if strcmp(obj.UpdateTimer.Running, 'on')
                runFlag = true;
            else
                runFlag = false;
            end
            if runFlag
                stop(obj.UpdateTimer);
            end
            obj.UpdateTimer.Period = obj.UpdatePeriod;
            if runFlag
                start(obj.UpdateTimer);
            end
        end

        function set_sim_param(obj, blockName, paramName, value)
            % 设置仿真参数
            % 输入:
            %   blockName: (char) 模型中模块的名称或路径 (相对于模型根目录)
            %   paramName: (char) 要设置的参数名称
            %   value: (char/double) 要设置的参数值

            % 如果是直接设置模型参数
            if isempty(blockName)
                blockName = obj.Model;
            else
                % 如果用户误将blockName包含了模型名，则直接使用，否则要加上模型名
                if isempty(regexp(blockName, ['^', obj.Model, '/'], 'once'))
                    blockName = [obj.Model, '/', blockName];
                end
            end
            if bdIsLoaded(obj.Model)
                set_param(blockName, paramName, num2str(value));
            end
        end

        function value = get_sim_param(obj, blockName, paramName)
            % 获取仿真参数
            % 输入:
            %   blockName: (char) 模型中模块的名称或路径 (相对于模型根目录)
            %   paramName: (char) 要获取的参数名称
            % 输出:
            %   value: (char/double) 参数值

            % 如果是直接设置模型参数
            if isempty(blockName)
                blockName = obj.Model;
            else
                % 如果用户误将blockName包含了模型名，则直接使用，否则要加上模型名
                if isempty(regexp(blockName, ['^', obj.Model, '/'], 'once'))
                    blockName = [obj.Model, '/', blockName];
                end
            end
            value = get_param(blockName, paramName);
        end

        function set_sim_time(obj, time)
            % 设置仿真时间
            % 输入:
            %   time: (char/double) 要设置的参数值
            
            if bdIsLoaded(obj.Model)
                if ismember(get_param(obj.Model, 'SimulationStatus'), {'stopped', 'initializing'})
                    % 仿真停止和初始化时才能修改仿真时间
                    set_param(obj.Model, 'StopTime', num2str(time));
                end
            end
        end

        function add_output(obj, outName)
            % 添加输出信号
            % 输入:
            %   outName: (char/string/cellstr) 要监控其输出的模块名称(或名称列表)

            outName = cellstr(outName);
            for i = 1:length(outName)
                if ~ismember(outName{i}, obj.OutList)
                    obj.OutList = [obj.OutList; outName(i)];
                end
            end
        end

        function remove_output(obj, outName)
            % 移除输出信号
            % 输入:
            %   outName: (char/string/cellstr) 要停止监控的模块名称(或名称列表)

            outName = cellstr(outName);
            for i = 1:length(outName)
                % 从列表里移除该输出的名称
                idxRemove = strcmp(obj.OutList, outName{i});
                obj.OutList(idxRemove) = [];
                % 删除结构体字段
                if isfield(obj.SimOutput, outName{i})
                    obj.SimOutput = rmfield(obj.SimOutput, outName{i});
                end
            end
        end

        function remove_output_all(obj)
            % 移除全部输出信号
            
            obj.OutList = {};
            obj.SimOutput = struct();
        end

        function outStruct = get_output(obj, outName)
            % 获取指定的输出数据结构体
            % 输入：
            %   outName: (char/string/cellstr) 要停止监控的模块名称(或名称列表)
            % 输出：
            %   outStruct：(struct) 输出结构体，包括字段t - 时间序列，val - 值序列。

            outName = cellstr(outName);
            outStruct = [];
            lenMin = inf; % 用于同步输出的长度
            for i = 1:numel(outName)
                if isfield(obj.SimOutput, outName{i})
                    outStructSingle = obj.SimOutput.(outName{i});
                    % 保证返回的数据长度一致
                    tLen = length(outStructSingle.t);
                    valLen = size(outStructSingle.val, 1);
                    len = min(tLen, valLen);
                    outStructSingle.t = outStructSingle.t(1:len);
                    outStructSingle.val = outStructSingle.val(1:len, :);
                    lenMin = min(len, lenMin);
                else
                    outStructSingle.t = [];
                    outStructSingle.val = [];
                end
                outStruct = [outStruct; outStructSingle];
            end
            % 同步各输出长度
            if numel(outName) > 1
                if ~isinf(lenMin)
                    for i = 1:numel(outName)
                        outStruct(i).t = outStruct(i).t(1:lenMin);
                        outStruct(i).val = outStruct(i).val(1:lenMin);
                    end
                end
            end
        end

        function start_simulation(obj)
            % 启动仿真

            % 将类实例发送到基础工作区，以供仿真回调访问
            assignin('base', obj.InstanceName, obj);
            % 如果模型未加载，则先加载模型
            if ~bdIsLoaded(obj.Model)
                load_system(obj.Model);
            end
            % 注册simulink回调
            obj.register_simulink_callback();
            % 发送仿真开始指令
            set_param(obj.Model, 'SimulationCommand', 'start');
            % 开启刷新定时器
            if strcmp(obj.UpdateTimer.Running, 'off')
                start(obj.UpdateTimer)
            end
        end

        function stop_simulation(obj)
            % 停止仿真
            % 如果模型已被加载且正在运行或暂停，则发送停止命令
            if bdIsLoaded(obj.Model)
                if ismember(get_param(obj.Model, 'SimulationStatus'), {'running', 'paused'})
                    set_param(obj.Model, 'SimulationCommand', 'stop');
                end
            end
        end

        function pause_simulation(obj)
            % 暂停仿真
            % 如果模型已被加载且正在运行，则发送暂停命令
            if bdIsLoaded(obj.Model)
                if strcmp(get_param(obj.Model, 'SimulationStatus'), 'running')
                    set_param(obj.Model, 'SimulationCommand', 'pause');
                    % 停止刷新定时器
                    if strcmp(obj.UpdateTimer.Running, 'on')
                        stop(obj.UpdateTimer)
                    end
                    % 执行自定义暂停仿真回调
                    if ~isempty(obj.PauseFcn)
                        obj.PauseFcn();
                    end
                end
            end
        end

        function continue_simulation(obj)
            % 继续仿真
            % 如果模型已被加载且已暂停，则发送继续命令
            if bdIsLoaded(obj.Model)
                if strcmp(get_param(obj.Model, 'SimulationStatus'), 'paused')
                    % 执行自定义继续仿真回调
                    if ~isempty(obj.ContinueFcn)
                        obj.ContinueFcn();
                    end
                    set_param(obj.Model, 'SimulationCommand', 'continue');
                    % 重新开启刷新定时器
                    if strcmp(obj.UpdateTimer.Running, 'off')
                        start(obj.UpdateTimer)
                    end
                end
            end
        end

        function sim_callback(obj, varargin)
            % Simulink回调函数 (由Simulink事件触发)
            % 输入:
            %   varargin: 由Simulink根据回调类型 (InitFcn, StopFcn, StartFcn/EventListener) 传入的参数。
            %             对于EventListener, varargin{3} 是触发事件的模块名。

            if nargin == 1
                % 有1个参数传入，表明是仿真的InitFcn或StopFcn调用
                % 获取模型的运行状态
                switch get_param(obj.Model, 'SimulationStatus')
                    case {'stopped', 'terminating'} % 如果仿真停止或正在停止
                        % 停止动作
                        obj.sim_action_stop();
                    case 'initializing'
                        % 初始化动作
                        obj.sim_action_init();
                end
            elseif nargin == 4
                % 有4个参数传入，表明是仿真的StartFcn调用，仿真正在运行
                outName = varargin{3}; % 获取调用的模块名
                % 获取最新的数据
                t = get_param(obj.Model, 'SimulationTime');
                rto = get_param(obj.Model + "/" + outName, 'RuntimeObject');
                val = rto.InputPort(1).Data;
                % 输出动作函数
                obj.sim_action_output(char(outName), t, val);
            end
        end

        function register_update_callback(obj, fcn)
            % 注册刷新回调
            % 输入:
            %   fcn: (function_handle) 当定时器触发时执行的回调函数句柄
            if isa(fcn, 'function_handle')
                obj.UpdateFcn = fcn;
            else
                error('输入必须是函数句柄');
            end
        end

        function register_init_callback(obj, fcn)
            % 注册初始化仿真回调
            % 输入:
            %   fcn: (function_handle) 当Simulink模型初始化时执行的回调函数句柄

             if isa(fcn, 'function_handle')
                obj.InitFcn = fcn;
            else
                error('输入必须是函数句柄');
            end
        end

        function register_stop_callback(obj, fcn)
            % 注册停止仿真回调
            % 输入:
            %   fcn: (function_handle) 当Simulink模型停止时执行的回调函数句柄

             if isa(fcn, 'function_handle')
                obj.StopFcn = fcn;
            else
                error('输入必须是函数句柄');
            end
        end

        function register_pause_callback(obj, fcn)
            % 注册暂停仿真回调
            % 输入:
            %   fcn: (function_handle) 当Simulink模型暂停时执行的回调函数句柄

             if isa(fcn, 'function_handle')
                obj.PauseFcn = fcn;
            else
                error('输入必须是函数句柄');
            end
        end

        function register_continue_callback(obj, fcn)
            % 注册继续仿真回调
            % 输入:
            %   fcn: (function_handle) 当Simulink模型暂停时执行的回调函数句柄

             if isa(fcn, 'function_handle')
                obj.ContinueFcn = fcn;
            else
                error('输入必须是函数句柄');
            end
        end
    end

    %% 私有方法
    methods (Access = private)
        function update_callback(obj)
            % 更新定时器回调
            
            try
                % 如果模型已被加载且处于停止状态
                if bdIsLoaded(obj.Model)
                    if strcmp(get_param(obj.Model, 'SimulationStatus'), 'stopped')
                        % 停止定时器
                        if strcmp(obj.UpdateTimer.Running, 'on') % 检查是否在运行
                            stop(obj.UpdateTimer);
                        end
                    end
                else % 如果模型未加载，也停止定时器
                    if strcmp(obj.UpdateTimer.Running, 'on')
                        stop(obj.UpdateTimer);
                    end
                end
                if ~isempty(obj.UpdateFcn)
                    % 执行用户设置的更新函数（如更新坐标区、文本框等）
                    obj.UpdateFcn();
                end
            catch ME
                % 打印错误堆栈信息
                obj.print_error(ME);
            end
        end

        function sim_action_init(obj)
            % 仿真初始化动作 (由sim_callback内部调用)

            try
                % 执行自定义初始化回调
                if ~isempty(obj.InitFcn)
                    obj.InitFcn();
                end
                % 初始化数据缓存
                obj.SimOutput = struct(); % 清空旧数据
                for i = 1:numel(obj.OutList)
                    outName = obj.OutList{i};
                    obj.SimOutput.(outName).t = [];
                    obj.SimOutput.(outName).val = [];
                end
            catch ME
                % 打印错误堆栈信息
                obj.print_error(ME);
            end
        end

        function sim_action_stop(obj)
            % 仿真停止动作 (由sim_callback内部调用)

            try
                % 停止刷新定时器
                if isa(obj.UpdateTimer, 'timer') && isvalid(obj.UpdateTimer) ...
                        && strcmp(obj.UpdateTimer.Running, 'on')
                    stop(obj.UpdateTimer);
                end
                % 再刷新最后一次
                obj.update_callback();
                % 执行自定义停止回调
                if ~isempty(obj.StopFcn)
                    obj.StopFcn();
                end
                % 从base工作区清除临时变量
                evalin("base", sprintf('clear %s hListener_%s', obj.InstanceName, obj.Model));
            catch ME
                % 打印错误堆栈信息
                obj.print_error(ME);
            end
        end

        function sim_action_output(obj, outName, t, val)
            % 仿真输出动作，缓存接收到的最新数据 (由sim_callback内部调用)
            % 输入:
            %   outName: (char) 产生输出的模块名称
            %   t: (double) 当前仿真时间
            %   val: (any) 模块在该时刻的输出值

            try
                if isfield(obj.SimOutput, outName)
                    val = reshape(val, 1, []);
                    obj.SimOutput.(outName).t = [obj.SimOutput.(outName).t; t];
                    obj.SimOutput.(outName).val = [obj.SimOutput.(outName).val; val];
                end
            catch ME
                % 打印错误堆栈信息
                obj.print_error(ME);
            end
        end

        function register_simulink_callback(obj)
            % 注册simulink模型中的回调函数 (由sim_callback内部调用)

            % InitFcn内容
            initFcn = sprintf([
                'if ~exist(''%s'', ''var'')\n', ...
                '    error(''未找到变量%s'');\n', ...
                'else\n', ...
                '    %s.sim_callback();\n', ...
                'end'
                ], ...
                obj.InstanceName, ...
                obj.InstanceName, ...
                obj.InstanceName);
            % StopFcn内容
            stopFcn = sprintf([
                'if ~exist(''%s'', ''var'')\n', ...
                '    error(''未找到变量%s'');\n', ...
                'else\n', ...
                '    %s.sim_callback();\n', ...
                'end'
                ], ...
                obj.InstanceName, ...
                obj.InstanceName, ...
                obj.InstanceName);
            % 拼接StartFcn中用到的callBlocks列表字符串
            callBlocksStr = "";
            for i = 1:length(obj.OutList)
                callBlocksStr = callBlocksStr + sprintf('"%s" ', obj.OutList{i});
            end
            % StartFcn内容
            startFcn = sprintf([
                'if ~exist(''%s'', ''var'')\n', ...
                '    error(''未找到变量%s'');\n', ...
                'else\n', ...
                '    callBlocks = {%s};\n', ...
                '    hListener_%s = cell(length(callBlocks), 1);\n', ...
                '    for i = 1:length(callBlocks)\n', ...
                '        fullBlockPath = "%s" + "/" + callBlocks{i};\n', ...
                '        hListener_%s{i} = ...\n', ...
                '            add_exec_event_listener(fullBlockPath, ''PostOutputs'', ...\n', ...
                '            {@%s.sim_callback, callBlocks{i}});\n', ...
                '    end\n', ...
                'end\n', ...
                'clear i callBlocks fullBlockPath'
                ], ...
                obj.InstanceName, ...
                obj.InstanceName, ...
                callBlocksStr, ...
                obj.Model, ...
                obj.Model, ...
                obj.Model, ...
                obj.InstanceName);

            set_param(obj.Model, 'InitFcn', initFcn);
            set_param(obj.Model, 'StopFcn', stopFcn);
            if numel(obj.OutList) > 0
                set_param(obj.Model, 'StartFcn', startFcn);
            else
                set_param(obj.Model, 'StartFcn', '');
            end
        end
    end

    %% 静态方法
    methods (Access = private, Static)
        function print_error(ME)
            % 打印错误信息，由于定时器和仿真监听回调在错误发生后无法报错，
            % 所以使用try-catch和evalin实现base命令行打印错误信息。
            
            disp_in_base('ERROR: GuiSimLinker:回调函数发生错误：');
            disp_in_base(sprintf('TIME: %s', datetime));
            disp_in_base(sprintf('IDENTIFIER: %s', ME.identifier));
            disp_in_base(sprintf('MESSAGE: %s', ME.message));
            stackDepth = length(ME.stack);
            for d = 1:stackDepth
                disp_in_base(sprintf('FILE: %s', ME.stack(d).file));
                disp_in_base(sprintf('FUNCTION: %s', ME.stack(d).name));
                disp_in_base(sprintf('LINE: %d', ME.stack(d).line));
                disp_in_base('');
            end
            disp_in_base('===========================');
            disp_in_base('');
            
            function disp_in_base(str)
                % 将字符串打印到base命令行窗口
                
                % 修正转义字符
                str = strrep(str, '''', '''''');
                str = strrep(str, '\', '\\');
                str = strrep(str, '%', '%%');
                % 打印
                evalin('base', sprintf('fprintf(''%s\\n'')', str));
            end
        end
        
    end
end