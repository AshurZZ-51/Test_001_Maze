-- ============================================================================
-- ScoreCalculator.lua - 计分系统
-- 公式: 当局分数 = (基础分 + 平衡分) * 覆盖率系数 * 回合数系数
-- ============================================================================

local GameConfig = require("config.GameConfig")

local ScoreCalculator = {}

--- 计算覆盖率系数
---@param yinCount number 银铃占据数
---@param yangCount number 金灵占据数
---@param totalFloor number 总可行走格子数
---@return number completionRate 完成率
---@return number completionCoeff 覆盖率系数
local function CalcCompletionCoeff(yinCount, yangCount, totalFloor)
    if totalFloor <= 0 then return 0, 0.1 end
    local rate = (yinCount + yangCount) / totalFloor
    local coeff = 0.1
    for _, tier in ipairs(GameConfig.Scoring.COMPLETION_TIERS) do
        if rate >= tier.threshold then
            coeff = tier.coeff
            break
        end
    end
    return rate, coeff
end

--- 计算平衡分数
---@param yinCount number
---@param yangCount number
---@return number balanceScore 平衡分
---@return boolean failed 是否失败
local function CalcBalanceScore(yinCount, yangCount)
    local diff = math.abs(yinCount - yangCount)
    local smaller = math.min(yinCount, yangCount)

    -- 失败判定：差值大于其中一方的已占格子数
    if smaller > 0 and diff > smaller then
        return 0, true
    end
    -- 任一方为0也算失败
    if smaller == 0 and (yinCount + yangCount) > 0 then
        return 0, true
    end

    -- 根据差值查表
    for _, tier in ipairs(GameConfig.Scoring.BALANCE_TIERS) do
        if diff <= tier.maxDiff then
            return tier.score, false
        end
    end

    return 200, false
end

--- 计算回合数系数
---@param turnCount number 回合总数
---@return number turnCoeff
local function CalcTurnCoeff(turnCount)
    for _, tier in ipairs(GameConfig.Scoring.ROUND_COUNT_TIERS) do
        if turnCount <= tier.maxTurns then
            return tier.coeff
        end
    end
    return 2
end

--- 计算单局得分
---@param yinCount number 银铃占据数
---@param yangCount number 金灵占据数
---@param totalFloor number 总可行走格子数（不含墙壁）
---@param turnCount number 回合总数（10秒回合的次数）
---@param yinReachedCenter boolean 银铃是否到达圆心
---@param yangReachedCenter boolean 金灵是否到达圆心
---@return table result 计分结果
function ScoreCalculator.Calculate(yinCount, yangCount, totalFloor, turnCount,
                                    yinReachedCenter, yangReachedCenter)
    local result = {
        yinCount = yinCount,
        yangCount = yangCount,
        totalFloor = totalFloor,
        difference = math.abs(yinCount - yangCount),
        turnCount = turnCount,
        failed = false,
        score = 0,
        -- 分项明细
        baseScore = 0,
        balanceScore = 0,
        completionRate = 0,
        completionCoeff = 0,
        turnCoeff = 0,
        yinReachedCenter = yinReachedCenter,
        yangReachedCenter = yangReachedCenter,
        bothReachedCenter = yinReachedCenter and yangReachedCenter,
        halfPenalty = false,
    }

    -- 基础分 = 双方已占格子总数
    result.baseScore = yinCount + yangCount

    -- 平衡分
    local bScore, bFailed = CalcBalanceScore(yinCount, yangCount)
    result.balanceScore = bScore
    if bFailed then
        result.failed = true
        return result
    end

    -- 覆盖率系数
    result.completionRate, result.completionCoeff = CalcCompletionCoeff(
        yinCount, yangCount, totalFloor)

    -- 回合数系数
    result.turnCoeff = CalcTurnCoeff(turnCount)

    -- 总分
    local rawScore = (result.baseScore + result.balanceScore)
                    * result.completionCoeff
                    * result.turnCoeff

    -- 一方未到圆心则分数减半
    if not result.bothReachedCenter then
        rawScore = rawScore * GameConfig.Scoring.NOT_BOTH_CENTER_PENALTY
        result.halfPenalty = true
    end

    result.score = math.floor(rawScore)
    return result
end

return ScoreCalculator
