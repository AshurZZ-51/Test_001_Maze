-- ============================================================================
-- MazeRenderer.lua - 迷宫渲染模块（NanoVG 绘制）
-- ============================================================================
-- 在自定义 Widget 的 Render 中绘制高清像素风格的圆形迷宫
-- ============================================================================

local CircularGrid = require("core.CircularGrid")
local GameConfig = require("config.GameConfig")

local MazeRenderer = {}

--- 创建渲染器状态
---@param cellSize number 每格像素大小
---@return table renderer
function MazeRenderer.Create(cellSize)
    return {
        cellSize = cellSize or GameConfig.Grid.CELL_SIZE,
        offsetX = 0,
        offsetY = 0,
        gridPixelSize = 0,
        time = 0,           -- 动画计时
        claimAnims = {},     -- 占格动画 { {x, y, progress, fromColor, toColor}, ... }
    }
end

--- 计算渲染偏移（居中显示）
function MazeRenderer.UpdateLayout(renderer, grid, areaW, areaH)
    renderer.gridPixelSize = grid.size * renderer.cellSize
    renderer.offsetX = (areaW - renderer.gridPixelSize) / 2
    renderer.offsetY = (areaH - renderer.gridPixelSize) / 2
end

--- 更新动画
function MazeRenderer.Update(renderer, dt)
    renderer.time = renderer.time + dt

    -- 更新占格动画
    local anims = renderer.claimAnims
    local i = 1
    while i <= #anims do
        anims[i].progress = anims[i].progress + dt / GameConfig.Animation.CLAIM_DURATION
        if anims[i].progress >= 1.0 then
            table.remove(anims, i)
        else
            i = i + 1
        end
    end
end

--- 添加占格动画
function MazeRenderer.AddClaimAnim(renderer, x, y, cellType)
    local Colors = GameConfig.Colors
    local toColor
    if cellType == CircularGrid.YIN then
        toColor = Colors.YIN
    else
        toColor = Colors.YANG
    end

    renderer.claimAnims[#renderer.claimAnims + 1] = {
        x = x, y = y,
        progress = 0,
        fromColor = Colors.FLOOR,
        toColor = toColor,
    }
end

--- 获取格子颜色
local function GetCellColor(cellType)
    local C = GameConfig.Colors
    if cellType == CircularGrid.EMPTY      then return C.FLOOR end
    if cellType == CircularGrid.WALL       then return C.WALL end
    if cellType == CircularGrid.YIN        then return C.YIN end
    if cellType == CircularGrid.YANG       then return C.YANG end
    if cellType == CircularGrid.CENTER     then return C.CENTER end
    if cellType == CircularGrid.ENTRANCE_A then return C.YIN end
    if cellType == CircularGrid.ENTRANCE_B then return C.YANG end
    return C.BG
end

--- 颜色插值
local function LerpColor(a, b, t)
    t = math.max(0, math.min(1, t))
    return {
        math.floor(a[1] + (b[1] - a[1]) * t),
        math.floor(a[2] + (b[2] - a[2]) * t),
        math.floor(a[3] + (b[3] - a[3]) * t),
        math.floor(a[4] + (b[4] - a[4]) * t),
    }
end

--- 绘制单个像素块（带斜面效果）
local function DrawPixelBlock(nvg, px, py, cs, color)
    local bevel = math.max(1, cs * 0.08) -- 斜面宽度

    -- 主体
    nvgBeginPath(nvg)
    nvgRect(nvg, px, py, cs, cs)
    nvgFillColor(nvg, nvgRGBA(color[1], color[2], color[3], color[4]))
    nvgFill(nvg)

    -- 顶部高光
    nvgBeginPath(nvg)
    nvgRect(nvg, px, py, cs, bevel)
    nvgFillColor(nvg, nvgRGBA(
        math.min(255, color[1] + 25),
        math.min(255, color[2] + 25),
        math.min(255, color[3] + 25),
        color[4]))
    nvgFill(nvg)

    -- 左侧高光
    nvgBeginPath(nvg)
    nvgRect(nvg, px, py + bevel, bevel, cs - bevel)
    nvgFillColor(nvg, nvgRGBA(
        math.min(255, color[1] + 15),
        math.min(255, color[2] + 15),
        math.min(255, color[3] + 15),
        color[4]))
    nvgFill(nvg)

    -- 底部阴影
    nvgBeginPath(nvg)
    nvgRect(nvg, px, py + cs - bevel, cs, bevel)
    nvgFillColor(nvg, nvgRGBA(
        math.max(0, color[1] - 20),
        math.max(0, color[2] - 20),
        math.max(0, color[3] - 20),
        color[4]))
    nvgFill(nvg)

    -- 右侧阴影
    nvgBeginPath(nvg)
    nvgRect(nvg, px + cs - bevel, py, bevel, cs - bevel)
    nvgFillColor(nvg, nvgRGBA(
        math.max(0, color[1] - 15),
        math.max(0, color[2] - 15),
        math.max(0, color[3] - 15),
        color[4]))
    nvgFill(nvg)
end

--- 绘制力量标记（阴阳符号）
local function DrawForceMarker(nvg, px, py, cs, isYin, isActive, time)
    local cx = px + cs / 2
    local cy = py + cs / 2
    local r = cs * 0.35

    -- 激活状态脉冲
    if isActive then
        local pulse = math.sin(time * GameConfig.Animation.PULSE_SPEED * 2 * math.pi) * 0.15 + 0.85
        r = r * pulse

        -- 外圈光晕
        local glowR = cs * 0.45
        local glowColor = isYin and GameConfig.Colors.ACTIVE_YIN or GameConfig.Colors.ACTIVE_YANG
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, glowR)
        nvgFillColor(nvg, nvgRGBA(glowColor[1], glowColor[2], glowColor[3],
            math.floor(glowColor[4] * (0.3 + 0.2 * math.sin(time * 3)))))
        nvgFill(nvg)
    end

    -- 主圆
    local color = isYin and GameConfig.Colors.YIN_MARKER or GameConfig.Colors.YANG_MARKER
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, r)
    nvgFillColor(nvg, nvgRGBA(color[1], color[2], color[3], 255))
    nvgFill(nvg)

    -- 内圆（对立色点）
    local innerColor = isYin and GameConfig.Colors.YANG_MARKER or GameConfig.Colors.YIN_MARKER
    local innerR = r * 0.35
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, innerR)
    nvgFillColor(nvg, nvgRGBA(innerColor[1], innerColor[2], innerColor[3], 255))
    nvgFill(nvg)

    -- 描边
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, r)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 80))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)
end

--- 绘制圆心光晕
local function DrawCenterGlow(nvg, px, py, cs, time)
    local cx = px + cs / 2
    local cy = py + cs / 2
    local glowR = cs * (0.8 + 0.2 * math.sin(time * GameConfig.Animation.GLOW_SPEED))
    local gc = GameConfig.Colors.CENTER_GLOW

    local grad = nvgRadialGradient(nvg, cx, cy, cs * 0.2, glowR,
        nvgRGBA(gc[1], gc[2], gc[3], gc[4]),
        nvgRGBA(gc[1], gc[2], gc[3], 0))
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, glowR)
    nvgFillPaint(nvg, grad)
    nvgFill(nvg)
end

--- 绘制锁定覆盖（到达圆心后）
local function DrawLockedOverlay(nvg, px, py, cs, time)
    local cx = px + cs / 2
    local cy = py + cs / 2
    -- 金色光环
    local alpha = math.floor(120 + 60 * math.sin(time * 2))
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, cs * 0.42)
    nvgStrokeColor(nvg, nvgRGBA(255, 220, 80, alpha))
    nvgStrokeWidth(nvg, 2)
    nvgStroke(nvg)
end

--- 绘制可移动高亮
local function DrawValidMoveHighlight(nvg, px, py, cs, time)
    local alpha = math.floor(80 + 40 * math.sin(time * 4))
    local vc = GameConfig.Colors.VALID_MOVE
    nvgBeginPath(nvg)
    nvgRect(nvg, px + 1, py + 1, cs - 2, cs - 2)
    nvgStrokeColor(nvg, nvgRGBA(vc[1], vc[2], vc[3], alpha))
    nvgStrokeWidth(nvg, 2)
    nvgStroke(nvg)
end

--- 主渲染函数
---@param renderer table 渲染器状态
---@param nvg userdata NanoVG 上下文
---@param grid table CircularGrid
---@param gameState table YinYangController 状态（可选）
---@param validMoves table 可移动列表（可选）
---@param baseX number 绘制区域左上角 X
---@param baseY number 绘制区域左上角 Y
function MazeRenderer.Render(renderer, nvg, grid, gameState, validMoves, baseX, baseY)
    local cs = renderer.cellSize
    local ox = baseX + renderer.offsetX
    local oy = baseY + renderer.offsetY

    -- 构建动画查找表
    local animLookup = {}
    for _, anim in ipairs(renderer.claimAnims) do
        animLookup[anim.y * 10000 + anim.x] = anim
    end

    -- 构建可移动查找表
    local validLookup = {}
    if validMoves then
        for _, m in ipairs(validMoves) do
            validLookup[m.y * 10000 + m.x] = true
        end
    end

    -- 绘制所有格子
    for y = 1, grid.size do
        for x = 1, grid.size do
            local cell = grid.cells[y][x]
            if cell ~= CircularGrid.OUTSIDE then
                local px = ox + (x - 1) * cs
                local py = oy + (y - 1) * cs

                -- 检查是否有占格动画
                local animKey = y * 10000 + x
                local anim = animLookup[animKey]
                local color
                if anim then
                    color = LerpColor(anim.fromColor, anim.toColor, anim.progress)
                else
                    color = GetCellColor(cell)
                end

                DrawPixelBlock(nvg, px, py, cs, color)

                -- 圆心光晕
                if cell == CircularGrid.CENTER then
                    DrawCenterGlow(nvg, px, py, cs, renderer.time)
                end

                -- 可移动高亮
                if validLookup[animKey] then
                    DrawValidMoveHighlight(nvg, px, py, cs, renderer.time)
                end
            end
        end
    end

    -- 绘制力量标记
    if gameState then
        -- 银铃（阴）
        local yinPx = ox + (gameState.yinPos.x - 1) * cs
        local yinPy = oy + (gameState.yinPos.y - 1) * cs
        local yinActive = gameState.activeForce == "yin" and not gameState.yinLocked
        DrawForceMarker(nvg, yinPx, yinPy, cs, true, yinActive, renderer.time)
        -- 锁定标记
        if gameState.yinLocked then
            DrawLockedOverlay(nvg, yinPx, yinPy, cs, renderer.time)
        end

        -- 金灵（阳）
        local yangPx = ox + (gameState.yangPos.x - 1) * cs
        local yangPy = oy + (gameState.yangPos.y - 1) * cs
        local yangActive = gameState.activeForce == "yang" and not gameState.yangLocked
        DrawForceMarker(nvg, yangPx, yangPy, cs, false, yangActive, renderer.time)
        if gameState.yangLocked then
            DrawLockedOverlay(nvg, yangPx, yangPy, cs, renderer.time)
        end
    end
end

--- 屏幕坐标转网格坐标
---@return number|nil gridX, number|nil gridY
function MazeRenderer.ScreenToGrid(renderer, grid, screenX, screenY, baseX, baseY)
    local ox = baseX + renderer.offsetX
    local oy = baseY + renderer.offsetY
    local localX = screenX - ox
    local localY = screenY - oy

    local gx = math.floor(localX / renderer.cellSize) + 1
    local gy = math.floor(localY / renderer.cellSize) + 1

    if CircularGrid.IsInBounds(grid, gx, gy) then
        return gx, gy
    end
    return nil, nil
end

return MazeRenderer
