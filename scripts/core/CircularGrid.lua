-- ============================================================================
-- CircularGrid.lua - 圆形网格数据结构
-- ============================================================================

local CircularGrid = {}

-- Cell 状态常量
CircularGrid.OUTSIDE    = 0   -- 圆外区域
CircularGrid.EMPTY      = 1   -- 未占据地砖
CircularGrid.WALL       = 2   -- 不可通行墙壁
CircularGrid.YIN        = 3   -- 被阴力量占据
CircularGrid.YANG       = 4   -- 被阳力量占据
CircularGrid.CENTER     = 5   -- 圆心交汇点
CircularGrid.ENTRANCE_A = 6   -- 阴入口
CircularGrid.ENTRANCE_B = 7   -- 阳入口

--- 创建一个指定半径的圆形网格
---@param radius number 半径（格子数）
---@return table grid 网格对象
function CircularGrid.Create(radius)
    local diameter = radius * 2 + 1
    local cx = radius + 1   -- 1-based 圆心
    local cy = radius + 1

    local grid = {
        radius = radius,
        size = diameter,
        centerX = cx,
        centerY = cy,
        cells = {},
        entranceA = { x = 0, y = 0 },
        entranceB = { x = 0, y = 0 },
        floorCount = 0,
    }

    -- 初始化：圆内 EMPTY，圆外 OUTSIDE
    for y = 1, diameter do
        grid.cells[y] = {}
        for x = 1, diameter do
            local dx = x - cx
            local dy = y - cy
            local dist = math.sqrt(dx * dx + dy * dy)
            if dist < radius then
                grid.cells[y][x] = CircularGrid.EMPTY
            else
                grid.cells[y][x] = CircularGrid.OUTSIDE
            end
        end
    end

    return grid
end

--- 判断坐标是否在圆形边界内
function CircularGrid.IsInBounds(grid, x, y)
    return x >= 1 and x <= grid.size
       and y >= 1 and y <= grid.size
       and grid.cells[y][x] ~= CircularGrid.OUTSIDE
end

--- 判断坐标是否可行走（非墙、非圆外）
function CircularGrid.IsWalkable(grid, x, y)
    if not CircularGrid.IsInBounds(grid, x, y) then return false end
    local cell = grid.cells[y][x]
    return cell ~= CircularGrid.WALL and cell ~= CircularGrid.OUTSIDE
end

--- 获取四方向邻居列表
function CircularGrid.GetNeighbors(grid, x, y)
    local neighbors = {}
    local dirs = { {0, -1}, {0, 1}, {-1, 0}, {1, 0} }
    for _, d in ipairs(dirs) do
        local nx, ny = x + d[1], y + d[2]
        if CircularGrid.IsInBounds(grid, nx, ny) then
            neighbors[#neighbors + 1] = { x = nx, y = ny }
        end
    end
    return neighbors
end

--- 统计指定类型的格子数量
function CircularGrid.CountCells(grid, cellType)
    local count = 0
    for y = 1, grid.size do
        for x = 1, grid.size do
            if grid.cells[y][x] == cellType then
                count = count + 1
            end
        end
    end
    return count
end

--- 统计所有可行走格子（EMPTY + CENTER + ENTRANCE）
function CircularGrid.CountFloorTiles(grid)
    local count = 0
    for y = 1, grid.size do
        for x = 1, grid.size do
            local c = grid.cells[y][x]
            if c ~= CircularGrid.OUTSIDE and c ~= CircularGrid.WALL then
                count = count + 1
            end
        end
    end
    return count
end

--- BFS 检查所有可行走格子是否连通
function CircularGrid.IsFullyConnected(grid)
    -- 找一个起始可行走格子
    local startX, startY = nil, nil
    local totalWalkable = 0

    for y = 1, grid.size do
        for x = 1, grid.size do
            if CircularGrid.IsWalkable(grid, x, y) then
                totalWalkable = totalWalkable + 1
                if not startX then
                    startX, startY = x, y
                end
            end
        end
    end

    if not startX then return true end -- 没有可行走格子也视为连通

    -- BFS
    local visited = {}
    local queue = { { x = startX, y = startY } }
    local key = startY * 10000 + startX
    visited[key] = true
    local reachCount = 1
    local head = 1

    while head <= #queue do
        local cur = queue[head]
        head = head + 1

        local dirs = { {0, -1}, {0, 1}, {-1, 0}, {1, 0} }
        for _, d in ipairs(dirs) do
            local nx, ny = cur.x + d[1], cur.y + d[2]
            local nkey = ny * 10000 + nx
            if not visited[nkey] and CircularGrid.IsWalkable(grid, nx, ny) then
                visited[nkey] = true
                reachCount = reachCount + 1
                queue[#queue + 1] = { x = nx, y = ny }
            end
        end
    end

    return reachCount == totalWalkable
end

return CircularGrid
