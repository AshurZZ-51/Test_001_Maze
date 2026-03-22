-- ============================================================================
-- YinYangController.lua - 金灵/银铃 计时回合控制系统
-- 每10秒切换操作对象，回合内可连续移动
-- ============================================================================

local CircularGrid = require("core.CircularGrid")
local GameConfig = require("config.GameConfig")

local YinYangController = {}

--- 创建控制器状态
---@param grid table CircularGrid 实例
---@return table state 控制器状态
function YinYangController.Create(grid)
    -- 入口格子算作初始占据
    grid.cells[grid.entranceA.y][grid.entranceA.x] = CircularGrid.YIN
    grid.cells[grid.entranceB.y][grid.entranceB.x] = CircularGrid.YANG

    return {
        grid = grid,
        yinPos = { x = grid.entranceA.x, y = grid.entranceA.y },
        yangPos = { x = grid.entranceB.x, y = grid.entranceB.y },
        activeForce = "yang",   -- 金灵先手
        yinCount = 1,           -- 银铃占据格子数
        yangCount = 1,          -- 金灵占据格子数
        turnCount = 1,          -- 当前第几回合（10秒=1回合）
        moveCount = 0,          -- 总移动步数
        moveHistory = {},       -- 移动历史（用于撤销）

        -- 计时
        turnTimer = GameConfig.Turn.DURATION,  -- 当前回合剩余时间
        isWarning = false,      -- 是否在警告期

        -- 到达圆心
        yinReachedCenter = false,
        yangReachedCenter = false,
        yinLocked = false,      -- 银铃到达圆心后锁定
        yangLocked = false,     -- 金灵到达圆心后锁定

        -- 最终回合（一方到达圆心后的最后10秒）
        isFinalTurn = false,

        -- 结束
        isComplete = false,
        completionReason = nil,  -- "both_center" | "both_stuck" | "final_turn_end"
    }
end

--- 获取当前活动力量的位置
function YinYangController.GetActivePos(state)
    if state.activeForce == "yin" then
        return state.yinPos
    else
        return state.yangPos
    end
end

--- 获取当前活动力量对应的 cell 类型
function YinYangController.GetActiveCellType(state)
    if state.activeForce == "yin" then
        return CircularGrid.YIN
    else
        return CircularGrid.YANG
    end
end

--- 获取对方力量对应的 cell 类型
function YinYangController.GetOpponentCellType(state)
    if state.activeForce == "yin" then
        return CircularGrid.YANG
    else
        return CircularGrid.YIN
    end
end

--- 获取力量显示名称
function YinYangController.GetForceName(force)
    if force == "yang" then
        return GameConfig.Names.YANG
    else
        return GameConfig.Names.YIN
    end
end

--- 获取当前可用移动列表
---@return table moves 可移动位置列表
function YinYangController.GetValidMoves(state)
    if state.isComplete then return {} end

    -- 当前方被锁定则无可用移动
    if state.activeForce == "yin" and state.yinLocked then return {} end
    if state.activeForce == "yang" and state.yangLocked then return {} end

    local pos = YinYangController.GetActivePos(state)
    local grid = state.grid
    local blocked = YinYangController.GetOpponentCellType(state)
    local ownType = YinYangController.GetActiveCellType(state)
    local moves = {}

    local dirs = {
        { dx = 0,  dy = -1, name = "up" },
        { dx = 0,  dy = 1,  name = "down" },
        { dx = -1, dy = 0,  name = "left" },
        { dx = 1,  dy = 0,  name = "right" },
    }

    for _, d in ipairs(dirs) do
        local nx, ny = pos.x + d.dx, pos.y + d.dy
        if CircularGrid.IsInBounds(grid, nx, ny) then
            local cell = grid.cells[ny][nx]
            if cell ~= CircularGrid.WALL
               and cell ~= CircularGrid.OUTSIDE
               and cell ~= blocked
               and cell ~= ownType then
                moves[#moves + 1] = {
                    x = nx, y = ny,
                    direction = d.name,
                    isNewTile = (cell == CircularGrid.EMPTY or cell == CircularGrid.CENTER),
                }
            end
        end
    end

    return moves
end

--- 根据方向字符串获取偏移
local function DirectionToOffset(direction)
    if direction == "up"    then return  0, -1 end
    if direction == "down"  then return  0,  1 end
    if direction == "left"  then return -1,  0 end
    if direction == "right" then return  1,  0 end
    return 0, 0
end

--- 执行移动（不再自动切换方，由计时器控制）
---@param state table 控制器状态
---@param direction string 方向
---@return boolean success
function YinYangController.ExecuteMove(state, direction)
    if state.isComplete then return false end

    -- 当前方被锁定不能移动
    if state.activeForce == "yin" and state.yinLocked then return false end
    if state.activeForce == "yang" and state.yangLocked then return false end

    local pos = YinYangController.GetActivePos(state)
    local dx, dy = DirectionToOffset(direction)
    local nx, ny = pos.x + dx, pos.y + dy
    local grid = state.grid
    local blocked = YinYangController.GetOpponentCellType(state)
    local ownType = YinYangController.GetActiveCellType(state)

    -- 验证移动合法性
    if not CircularGrid.IsInBounds(grid, nx, ny) then return false end
    local cell = grid.cells[ny][nx]
    if cell == CircularGrid.WALL or cell == CircularGrid.OUTSIDE
       or cell == blocked or cell == ownType then
        return false
    end

    -- 记录历史
    local historyEntry = {
        force = state.activeForce,
        fromX = pos.x, fromY = pos.y,
        toX = nx, toY = ny,
        prevCell = cell,
        turnCount = state.turnCount,
    }
    state.moveHistory[#state.moveHistory + 1] = historyEntry

    -- 占据格子（CENTER 特殊处理：标记到达但不改变格子类型）
    if cell == CircularGrid.EMPTY then
        grid.cells[ny][nx] = YinYangController.GetActiveCellType(state)
        if state.activeForce == "yin" then
            state.yinCount = state.yinCount + 1
        else
            state.yangCount = state.yangCount + 1
        end
    end

    -- 更新位置
    if state.activeForce == "yin" then
        state.yinPos = { x = nx, y = ny }
    else
        state.yangPos = { x = nx, y = ny }
    end

    state.moveCount = state.moveCount + 1

    -- 检查是否到达圆心
    if cell == CircularGrid.CENTER then
        if state.activeForce == "yin" then
            state.yinReachedCenter = true
            state.yinLocked = true
        else
            state.yangReachedCenter = true
            state.yangLocked = true
        end

        -- 双方都到达圆心 → 立即结束
        if state.yinReachedCenter and state.yangReachedCenter then
            state.isComplete = true
            state.completionReason = "both_center"
            return true
        end

        -- 一方到达 → 进入最终回合
        if not state.isFinalTurn then
            state.isFinalTurn = true
            -- 立即切换到另一方，开始最终10秒
            YinYangController.SwitchForce(state)
            state.turnTimer = GameConfig.Turn.FINAL_TURN_DURATION
            state.isWarning = false
        end
    end

    return true
end

--- 切换活动力量（开始新回合）
function YinYangController.SwitchForce(state)
    if state.activeForce == "yin" then
        state.activeForce = "yang"
    else
        state.activeForce = "yin"
    end
    state.turnCount = state.turnCount + 1
    state.turnTimer = GameConfig.Turn.DURATION
    state.isWarning = false
end

--- 更新计时器（每帧调用）
---@param state table
---@param dt number 帧间隔
---@return string|nil event 触发的事件
function YinYangController.UpdateTimer(state, dt)
    if state.isComplete then return nil end

    state.turnTimer = state.turnTimer - dt

    -- 警告检测
    if state.turnTimer <= GameConfig.Turn.WARNING_TIME then
        state.isWarning = true
    end

    -- 回合时间结束
    if state.turnTimer <= 0 then
        -- 最终回合结束 → 当局结束
        if state.isFinalTurn then
            state.isComplete = true
            state.completionReason = "final_turn_end"
            return "level_end"
        end

        -- 检查双方是否都无法移动
        -- 先检查对方（即将切换到的一方）
        YinYangController.SwitchForce(state)

        local nextMoves = YinYangController.GetValidMoves(state)
        if #nextMoves > 0 then
            -- 对方有路可走，正常切换
            return "switch"
        end

        -- 对方也无路可走，再查当前方（切换回来）
        YinYangController.SwitchForce(state)
        local currMoves = YinYangController.GetValidMoves(state)

        if #currMoves > 0 then
            -- 当前方还有路，跳过无路的对方，继续当前方
            -- 但仍计为新回合
            state.turnTimer = GameConfig.Turn.DURATION
            state.isWarning = false
            return "skip_switch"
        end

        -- 双方都无路可走
        state.isComplete = true
        state.completionReason = "both_stuck"
        return "level_end"
    end

    return nil
end

--- 撤销最后一步（仅在当前回合内有效）
---@return boolean success
function YinYangController.Undo(state)
    if #state.moveHistory == 0 then return false end
    if state.isComplete then return false end

    local entry = state.moveHistory[#state.moveHistory]

    -- 只允许撤销当前回合的操作
    if entry.turnCount ~= state.turnCount then return false end

    state.moveHistory[#state.moveHistory] = nil

    -- 检查是否撤销了到达圆心的操作
    if entry.prevCell == CircularGrid.CENTER then
        if entry.force == "yin" then
            state.yinReachedCenter = false
            state.yinLocked = false
        else
            state.yangReachedCenter = false
            state.yangLocked = false
        end
        -- 如果刚触发了最终回合，取消
        if state.isFinalTurn then
            state.isFinalTurn = false
            -- 切换回来
            YinYangController.SwitchForce(state)
            state.turnCount = state.turnCount - 2 -- SwitchForce增了1，到达圆心时也增了1
            if state.turnCount < 1 then state.turnCount = 1 end
        end
    end

    -- 恢复位置
    if entry.force == "yin" then
        state.yinPos = { x = entry.fromX, y = entry.fromY }
    else
        state.yangPos = { x = entry.fromX, y = entry.fromY }
    end

    -- 恢复格子状态
    local grid = state.grid
    if entry.prevCell == CircularGrid.EMPTY then
        grid.cells[entry.toY][entry.toX] = CircularGrid.EMPTY
        if entry.force == "yin" then
            state.yinCount = state.yinCount - 1
        else
            state.yangCount = state.yangCount - 1
        end
    end

    state.moveCount = state.moveCount - 1

    return true
end

--- 根据点击的网格坐标推断移动方向
---@return string|nil direction
function YinYangController.GridPosToDirection(state, targetX, targetY)
    local pos = YinYangController.GetActivePos(state)
    local dx = targetX - pos.x
    local dy = targetY - pos.y

    if dx == 0 and dy == -1 then return "up" end
    if dx == 0 and dy == 1  then return "down" end
    if dx == -1 and dy == 0 then return "left" end
    if dx == 1 and dy == 0  then return "right" end

    return nil
end

return YinYangController
