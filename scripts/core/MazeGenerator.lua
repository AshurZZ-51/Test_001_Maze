-- ============================================================================
-- MazeGenerator.lua - 圆形迷宫生成器
-- ============================================================================
-- 算法：Connected Scatter
-- 1. 圆内全部 EMPTY
-- 2. 圆周对向放置两个入口
-- 3. 标记圆心
-- 4. 随机放墙，每次 BFS 验证连通性
-- ============================================================================

local CircularGrid = require("core.CircularGrid")

local MazeGenerator = {}

--- 在圆周上找到指定角度的最外层格子
local function FindPerimeterCell(grid, angle)
    local cx, cy = grid.centerX, grid.centerY
    for r = grid.radius, 1, -1 do
        local x = math.floor(cx + math.cos(angle) * r + 0.5)
        local y = math.floor(cy + math.sin(angle) * r + 0.5)
        if CircularGrid.IsInBounds(grid, x, y) then
            -- 确保不是圆心
            if x ~= cx or y ~= cy then
                return { x = x, y = y }
            end
        end
    end
    -- fallback：圆心旁边
    return { x = cx + 1, y = cy }
end

--- Fisher-Yates 洗牌
local function Shuffle(list)
    for i = #list, 2, -1 do
        local j = math.random(1, i)
        list[i], list[j] = list[j], list[i]
    end
end

--- 放置墙壁（保证连通性）
local function PlaceWalls(grid, targetRatio)
    -- 收集所有可放墙的格子（排除入口、圆心）
    local candidates = {}
    for y = 1, grid.size do
        for x = 1, grid.size do
            if grid.cells[y][x] == CircularGrid.EMPTY then
                candidates[#candidates + 1] = { x = x, y = y }
            end
        end
    end

    local totalFloor = #candidates + 3 -- +入口A、入口B、圆心
    local targetWalls = math.floor(totalFloor * targetRatio)

    Shuffle(candidates)

    local placed = 0
    for _, pos in ipairs(candidates) do
        if placed >= targetWalls then break end

        -- 尝试放墙
        grid.cells[pos.y][pos.x] = CircularGrid.WALL

        -- 验证连通性
        if CircularGrid.IsFullyConnected(grid) then
            placed = placed + 1
        else
            -- 撤回
            grid.cells[pos.y][pos.x] = CircularGrid.EMPTY
        end
    end

    return placed
end

--- 确保入口至少有 2 个可行走邻居
--- 如果不足，将相邻的墙壁移除（优先移除圆内墙壁）
local function EnsureEntranceConnectivity(grid, entrance)
    local dirs = { {0, -1}, {0, 1}, {-1, 0}, {1, 0} }

    -- 统计当前可行走邻居
    local walkableCount = 0
    local wallNeighbors = {}

    for _, d in ipairs(dirs) do
        local nx, ny = entrance.x + d[1], entrance.y + d[2]
        if CircularGrid.IsInBounds(grid, nx, ny) then
            if CircularGrid.IsWalkable(grid, nx, ny) then
                walkableCount = walkableCount + 1
            elseif grid.cells[ny][nx] == CircularGrid.WALL then
                wallNeighbors[#wallNeighbors + 1] = { x = nx, y = ny }
            end
        end
    end

    -- 需要至少 2 个可行走邻居
    while walkableCount < 2 and #wallNeighbors > 0 do
        -- 移除一面墙
        local wall = table.remove(wallNeighbors, 1)
        grid.cells[wall.y][wall.x] = CircularGrid.EMPTY
        walkableCount = walkableCount + 1
    end
end

--- 清除圆心周围所有墙壁（包括直接相邻和对角线格子）
--- 确保圆心区域完全畅通
local function ClearCenterWalls(grid)
    local cx, cy = grid.centerX, grid.centerY
    -- 清除圆心周围 3x3 区域内所有墙壁
    for dy = -1, 1 do
        for dx = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                local nx, ny = cx + dx, cy + dy
                if CircularGrid.IsInBounds(grid, nx, ny)
                   and grid.cells[ny][nx] == CircularGrid.WALL then
                    grid.cells[ny][nx] = CircularGrid.EMPTY
                end
            end
        end
    end
end

--- 生成圆形迷宫
---@param radius number 半径
---@param wallRatio number 墙壁比例 (0.0~0.5)
---@param seed number 随机种子
---@return table grid 生成的迷宫网格
function MazeGenerator.Generate(radius, wallRatio, seed)
    math.randomseed(seed)

    local grid = CircularGrid.Create(radius)

    -- 放置入口（对向，带随机偏移）
    local baseAngle = math.random() * 2 * math.pi
    local offsetAngle = (math.random() - 0.5) * 0.4 -- +-0.2弧度随机偏移

    grid.entranceA = FindPerimeterCell(grid, baseAngle)
    grid.entranceB = FindPerimeterCell(grid, baseAngle + math.pi + offsetAngle)

    -- 确保两个入口不重叠
    if grid.entranceA.x == grid.entranceB.x and grid.entranceA.y == grid.entranceB.y then
        grid.entranceB = FindPerimeterCell(grid, baseAngle + math.pi + 0.5)
    end

    -- 标记入口和圆心
    grid.cells[grid.entranceA.y][grid.entranceA.x] = CircularGrid.ENTRANCE_A
    grid.cells[grid.entranceB.y][grid.entranceB.x] = CircularGrid.ENTRANCE_B
    grid.cells[grid.centerY][grid.centerX] = CircularGrid.CENTER

    -- 放置墙壁
    PlaceWalls(grid, wallRatio)

    -- 清除圆心周围所有墙体（确保圆心可从各方向到达）
    ClearCenterWalls(grid)

    -- 保证每个入口至少有 2 个可行走邻居
    EnsureEntranceConnectivity(grid, grid.entranceA)
    EnsureEntranceConnectivity(grid, grid.entranceB)

    -- 统计地砖数
    grid.floorCount = CircularGrid.CountFloorTiles(grid)

    return grid
end

--- 获取指定局数的迷宫配置
function MazeGenerator.GetRoundConfig(round)
    local Config = require("config.GameConfig")
    return {
        radius = Config.Grid.BASE_RADIUS + (round - 1) * Config.Grid.RADIUS_INCREMENT,
        wallRatio = Config.Grid.WALL_RATIO + (round - 1) * Config.Grid.WALL_RATIO_INCREMENT,
        seed = os.time() + round * 1000 + math.random(1, 9999),
    }
end

return MazeGenerator
