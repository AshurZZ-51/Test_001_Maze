-- ============================================================================
-- GameConfig.lua - 阴阳迷宫全局配置
-- ============================================================================

local GameConfig = {}

-- 网格配置
GameConfig.Grid = {
    BASE_RADIUS = 6,            -- 第1局半径（格子数）
    RADIUS_INCREMENT = 2,       -- 每局半径增长
    CELL_SIZE = 24,             -- 每格像素大小（基准像素）
    WALL_RATIO = 0.20,          -- 第1局墙壁比例
    WALL_RATIO_INCREMENT = 0.04,-- 每局墙壁比例增长
}

-- 回合计时
GameConfig.Turn = {
    DURATION = 10.0,            -- 每回合时长（秒）
    WARNING_TIME = 3.0,         -- 最后 N 秒警告
    FINAL_TURN_DURATION = 10.0, -- 一方到达圆心后另一方最后一回合时长
}

-- 计分配置
GameConfig.Scoring = {
    -- 覆盖率系数（完成率 → 系数）
    COMPLETION_TIERS = {
        { threshold = 1.00, coeff = 3.0 },   -- 100%
        { threshold = 0.80, coeff = 1.0 },   -- 80%+
        { threshold = 0.50, coeff = 0.7 },   -- 50%+
        { threshold = 0.30, coeff = 0.5 },   -- 30%+
        { threshold = 0.10, coeff = 0.3 },   -- 10%+
        { threshold = 0.00, coeff = 0.1 },   -- <10%
    },
    -- 平衡分数
    BALANCE_TIERS = {
        { maxDiff = 0,  score = 500 },   -- 差值=0
        { maxDiff = 10, score = 400 },   -- 差值 1~10
        { maxDiff = 15, score = 300 },   -- 差值 11~15
        { maxDiff = math.huge, score = 200 }, -- 差值>15 但未失败
    },
    -- 回合数系数
    ROUND_COUNT_TIERS = {
        { maxTurns = 6,   coeff = 10 },
        { maxTurns = 14,  coeff = 8 },
        { maxTurns = 28,  coeff = 6 },
        { maxTurns = 56,  coeff = 4 },
        { maxTurns = math.huge, coeff = 2 },
    },
    -- 一方未到圆心的惩罚
    NOT_BOTH_CENTER_PENALTY = 0.5,
}

-- 运行配置
GameConfig.Run = {
    TOTAL_ROUNDS = 5,           -- 每轮5局
}

-- 力量名称
GameConfig.Names = {
    YANG = "金灵",              -- 阳
    YIN  = "银铃",              -- 阴
}

-- 渲染颜色
GameConfig.Colors = {
    YIN           = { 45,  35,  75, 255},   -- 深紫（阴/银铃）
    YANG          = {245, 235, 210, 255},   -- 暖白（阳/金灵）
    YIN_MARKER    = { 80,  60, 140, 255},   -- 银铃标记
    YANG_MARKER   = {220, 200, 160, 255},   -- 金灵标记
    WALL          = { 60,  58,  65, 255},   -- 墙壁
    WALL_LIGHT    = { 80,  78,  85, 255},   -- 墙壁高光
    WALL_DARK     = { 40,  38,  45, 255},   -- 墙壁阴影
    FLOOR         = {140, 135, 125, 255},   -- 地砖
    FLOOR_LIGHT   = {160, 155, 145, 255},   -- 地砖高光
    FLOOR_DARK    = {120, 115, 105, 255},   -- 地砖阴影
    CENTER        = {220, 190,  50, 255},   -- 圆心（金色）
    CENTER_GLOW   = {255, 220,  80, 120},   -- 圆心光晕
    ENTRANCE_A    = { 90,  60, 180, 255},   -- 入口A（银铃色系）
    ENTRANCE_B    = {240, 220, 170, 255},   -- 入口B（金灵色系）
    BG            = { 18,  16,  22, 255},   -- 背景
    GRID_LINE     = { 50,  48,  55, 100},   -- 格线
    VALID_MOVE    = {100, 220, 100, 150},   -- 可移动高亮
    ACTIVE_YIN    = {120,  90, 200, 200},   -- 银铃激活状态
    ACTIVE_YANG   = {255, 240, 200, 200},   -- 金灵激活状态
    WARNING       = {240,  80,  80, 255},   -- 倒计时警告
    WARNING_BG    = {240,  80,  80,  40},   -- 警告背景
}

-- 动画配置
GameConfig.Animation = {
    CLAIM_DURATION = 0.15,      -- 占格动画时长
    MOVE_DURATION  = 0.10,      -- 移动动画时长
    PULSE_SPEED    = 2.5,       -- 脉冲速度
    GLOW_SPEED     = 1.5,       -- 光晕速度
}

return GameConfig
