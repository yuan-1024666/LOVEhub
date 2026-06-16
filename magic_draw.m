function magic_draw()
    % ============================================================
    % LoveHub - 绳子扭成爱心 (Linear Algebra Morph)
    %   ● 按住拖动 = 画黑色线条
    %   ● 松手 3 秒后 = 线条像绳子一样扭变成爱心曲线
    %   ● 变形完成后 = 爱心曲线爆开成飘散小爱心
    % ============================================================
    
    % ---------- 爱心参数方程 (返回 N×2 矩阵) ----------
    %   Y 取负以适配 axes YDir='reverse'（鼠标坐标系）
    heart_func = @(t) [16*sin(t(:)).^3, ...
                       -(13*cos(t(:)) - 5*cos(2*t(:)) - 2*cos(3*t(:)) - cos(4*t(:)))];
    
    % ---------- 爱心小模板 (飘散粒子用) ----------
    t_small = linspace(0, 2*pi, 40);
    htmp = heart_func(t_small);
    rng_h = max(htmp) - min(htmp);
    smallHeartTmpl = htmp / max(rng_h) * 15;   % 归一化爱心模板
    heartScaleVal = 0.55;
    
    % ---------- 创建 GUI ----------
    fig = figure('Name', 'LoveHub - Draw & Morph to Heart', ...
                 'Position', [100, 100, 900, 700], ...
                 'Color', [0.95 0.95 0.95], ...
                 'MenuBar', 'none', 'ToolBar', 'none', ...
                 'NumberTitle', 'off', 'Resize', 'off');
    
    ax = axes('Parent', fig, 'Units', 'pixels', ...
              'Position', [50, 100, 800, 550], 'Color', 'w', ...
              'Box', 'on', 'XTick', [], 'YTick', []);
    hold(ax, 'on');
    xlim(ax, [0, 800]); ylim(ax, [0, 550]);
    set(ax, 'YDir', 'reverse');
    title(ax, '画一条线 → 3秒后扭成爱心 💕', 'FontSize', 14, ...
          'FontName', 'Microsoft YaHei', 'Color', [0.8 0.15 0.25]);
    
    % ---------- 控制按钮 ----------
    uicontrol('Style', 'pushbutton', 'String', '🗑 清空', ...
              'Position', [340, 40, 90, 38], 'FontSize', 11, ...
              'Callback', @onClear);
    uicontrol('Style', 'pushbutton', 'String', '💕 全部变形', ...
              'Position', [450, 40, 100, 38], 'FontSize', 11, ...
              'Callback', @onMorphAll);
    uicontrol('Style', 'text', ...
              'String', '按住拖动 = 画线 | 松手等待 = 线条扭成爱心 | 完成后爆开', ...
              'Position', [170, 72, 600, 20], 'FontSize', 9, ...
              'BackgroundColor', [0.95 0.95 0.95], 'ForegroundColor', [0.4 0.4 0.4]);
    
    % ---------- 状态 ----------
    isDrawing = false;
    curPts = [];          % 当前正在画的点
    curHandle = [];       % 当前线条句柄
    
    % 变形队列: struct('handle', h, 'src', N×2, 'dst', N×2, 'tStart', tic, 'morphing', bool)
    morphList = {};
    
    % 飘散粒子: struct('handles', arr, 'x', [], 'y', [], 'vx', [], 'vy', [], 'alpha', [], 'rot', [], 'scl', [])
    particleList = {};
    
    % ---------- 鼠标事件 ----------
    set(fig, 'WindowButtonDownFcn', @onMouseDown);
    set(fig, 'WindowButtonMotionFcn', @onMouseMove);
    set(fig, 'WindowButtonUpFcn', @onMouseUp);
    
    % ---------- 定时器 ----------
    tmr = timer('ExecutionMode', 'fixedRate', 'Period', 0.03, ...
                'TimerFcn', @onFrame, 'BusyMode', 'drop');
    start(tmr);
    set(fig, 'CloseRequestFcn', @(~,~)onClose());
    
    % ================================================================
    % 每帧更新
    % ================================================================
    function onFrame(~, ~)
        if ~isvalid(fig), return; end
        
        % ---- Step 1: 查找所有到期未变形的线条，计算目标爱心 ----
        for i = 1:length(morphList)
            item = morphList{i};
            if ~item.morphing && toc(item.tStart) >= 3
                [targetPts, ~, hScale] = computeHeartTarget(item.src);
                item.dst = targetPts;
                item.morphing = true;
                item.tStart = tic;              % 重置为变形起始时间
                item.heartScale = hScale;
                morphList{i} = item;
                set(item.handle, 'Color', [0.9 0.2 0.3]);  % 变红提示
            end
        end
        
        % ---- Step 2: 更新变形中的线条 (逐点线性插值) ----
        i = length(morphList);
        while i >= 1
            item = morphList{i};
            if ~item.morphing
                i = i - 1;
                continue;
            end
            
            elapsed = toc(item.tStart);
            morphDuration = 1.5;   % 1.5 秒变形
            
            if elapsed >= morphDuration
                % 变形完成 → 爆炸成飘散爱心
                doExplode(item);
                delete(item.handle);
                morphList(i) = [];
            else
                % ★ 线性代数: P(t) = (1-λ)·P_src + λ·P_dst
                lambda = elapsed / morphDuration;
                lambda = easeInOutCubic(lambda);
                
                interpPts = (1 - lambda) * item.src + lambda * item.dst;
                set(item.handle, 'XData', interpPts(:,1), ...
                                 'YData', interpPts(:,2), ...
                                 'LineWidth', 2.5 + 2*(1 - lambda));
            end
            i = i - 1;
        end
        
        % ---- Step 3: 更新飘散爱心粒子 ----
        i = length(particleList);
        while i >= 1
            p = particleList{i};
            
            % 物理更新
            p.vy = p.vy + 0.12;          % 重力
            p.x  = p.x + p.vx;
            p.y  = p.y + p.vy;
            p.alpha = p.alpha - 2;        % 衰减
            p.rot   = p.rot + 0.04;       % 旋转
            
            aliveMask = p.alpha > 0;
            if ~any(aliveMask)
                % 全部透明 → 删除
                for j = 1:length(p.handles)
                    if isvalid(p.handles(j)), delete(p.handles(j)); end
                end
                particleList(i) = [];
            else
                % 保留存活粒子
                p.x = p.x(aliveMask); p.y = p.y(aliveMask);
                p.vx = p.vx(aliveMask); p.vy = p.vy(aliveMask);
                p.alpha = p.alpha(aliveMask); p.rot = p.rot(aliveMask);
                p.scl = p.scl(aliveMask);
                
                % 删除已透明粒子的图形句柄
                deadIdx = find(~aliveMask);
                for j = 1:length(deadIdx)
                    di = deadIdx(j);
                    if di <= length(p.handles) && isvalid(p.handles(di))
                        delete(p.handles(di));
                    end
                end
                p.handles = p.handles(aliveMask);
                particleList{i} = p;
                
                % 更新存活粒子的位置
                for j = 1:length(p.handles)
                    if isvalid(p.handles(j))
                        % ★ 线性代数: 仿射变换爱心模板
                        s = p.scl(j);  th = p.rot(j);
                        R = [cos(th), -sin(th); sin(th), cos(th)];
                        SR = s * R;
                        hpts = heartScaleVal * smallHeartTmpl * SR';
                        hpts(:,1) = hpts(:,1) + p.x(j);
                        hpts(:,2) = hpts(:,2) + p.y(j);
                        set(p.handles(j), 'XData', hpts(:,1), 'YData', hpts(:,2), ...
                            'FaceAlpha', p.alpha(j)/255);
                    end
                end
            end
            i = i - 1;
        end
        
        drawnow limitrate;
    end

    % ================================================================
    % computeHeartTarget: 计算一条线对应的爱心曲线目标
    %   1. 在爱心参数曲线上按弧长均匀采样 N 个点
    %   2. 缩放使爱心尺寸 ≈ 原线条尺寸
    %   3. 平移到原线条的几何中心
    % ================================================================
    function [heartPts, heartCenter, hScale] = computeHeartTarget(src)
        % 直接在参数空间均匀采样爱心曲线点
        % ★ 关键: 爱心点数必须与 src 点数一致，否则 (1-λ)*src + λ*dst 维度不匹配
        N = size(src, 1);
        
        t_vals = linspace(0, 2*pi, N)';
        heartPts = heart_func(t_vals);        % N×2 矩阵 (与 src 同维度)
        
        % 缩放匹配
        srcRange = max(src) - min(src);
        hRange = max(heartPts) - min(heartPts);
        if max(hRange) < 1e-6
            hScale = 15 / 16;
        else
            hScale = max(srcRange) / max(hRange) * 0.85;
        end
        heartPts = hScale * heartPts;         % 标量 × 矩阵
        
        % 平移到 src 重心
        srcCenter = mean(src);
        hCenter = mean(heartPts);
        heartPts = heartPts + (srcCenter - hCenter);  % 广播加法
        heartCenter = srcCenter;
    end

    % ================================================================
    % doExplode: 从爱心曲线上采样点，生成飘散小爱心
    % ================================================================
    function doExplode(item)
        dst = item.dst;      % N×2 爱心曲线点
        M = min(25, size(dst, 1));
        sampIdx = round(linspace(1, size(dst, 1), M));
        pts = dst(sampIdx, :);
        
        angles = rand(M,1) * 2*pi;
        speeds = rand(M,1) * 2.5 + 1;
        vx = speeds .* cos(angles);
        vy = speeds .* sin(angles);
        
        alpha_vals = 255 * ones(M,1);
        rot_vals   = rand(M,1) * 2*pi;
        scl_vals   = rand(M,1) * 0.3 + 0.5;
        
        hArr = gobjects(M, 1);
        for j = 1:M
            s = scl_vals(j); th = rot_vals(j);
            R = [cos(th), -sin(th); sin(th), cos(th)];
            SR = s * R;
            hpts = item.heartScale * smallHeartTmpl * SR';
            hpts(:,1) = hpts(:,1) + pts(j,1);
            hpts(:,2) = hpts(:,2) + pts(j,2);
            hArr(j) = patch(ax, hpts(:,1), hpts(:,2), [1 0.25 0.35], ...
                            'EdgeColor', 'none', 'FaceAlpha', 1);
        end
        
        p = struct();
        p.handles = hArr;
        p.x = pts(:,1); p.y = pts(:,2);
        p.vx = vx; p.vy = vy;
        p.alpha = alpha_vals; p.rot = rot_vals; p.scl = scl_vals;
        particleList{end+1} = p;
    end

    % ================================================================
    % 缓动函数
    % ================================================================
    function v = easeInOutCubic(t)
        v = t.*t.*(3 - 2*t);
    end

    % ================================================================
    % 鼠标事件回调
    % ================================================================
    function onMouseDown(~,~)
        if ~isDrawing
            isDrawing = true;
            cp = get(ax, 'CurrentPoint');
            curPts = [cp(1,1), cp(1,2)];
            curHandle = plot(ax, NaN, NaN, 'k-', 'LineWidth', 3);
        end
    end
    
    function onMouseMove(~,~)
        if isDrawing
            cp = get(ax, 'CurrentPoint');
            if norm(cp(1,1:2) - curPts(end,:)) > 2
                curPts = [curPts; cp(1,1), cp(1,2)];
                set(curHandle, 'XData', curPts(:,1), 'YData', curPts(:,2));
            end
        end
    end
    
    function onMouseUp(~,~)
        if ~isDrawing, return; end
        isDrawing = false;
        
        if size(curPts, 1) > 4
            item = struct();
            item.handle = curHandle;
            item.src = curPts;
            item.dst = [];
            item.tStart = tic;
            item.morphing = false;
            item.heartScale = 0.55;
            morphList{end+1} = item;
        else
            delete(curHandle);
        end
        curPts = [];
        curHandle = [];
    end

    % ================================================================
    % 按钮回调
    % ================================================================
    function onClear(~,~)
        for i = 1:length(morphList)
            if isvalid(morphList{i}.handle), delete(morphList{i}.handle); end
        end
        morphList = {};
        for i = 1:length(particleList)
            for j = 1:length(particleList{i}.handles)
                if isvalid(particleList{i}.handles(j))
                    delete(particleList{i}.handles(j));
                end
            end
        end
        particleList = {};
    end
    
    function onMorphAll(~,~)
        % 立即让所有未开始变形的线条开始变形
        for i = 1:length(morphList)
            item = morphList{i};
            if ~item.morphing
                [targetPts, ~, hScale] = computeHeartTarget(item.src);
                item.dst = targetPts;
                item.morphing = true;
                item.tStart = tic;
                item.heartScale = hScale;
                morphList{i} = item;
                set(item.handle, 'Color', [0.9 0.2 0.3]);
            end
        end
    end
    
    function onClose()
        stop(tmr);
        delete(tmr);
        delete(fig);
    end
end