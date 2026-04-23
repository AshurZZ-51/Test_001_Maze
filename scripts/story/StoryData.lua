-- ============================================================================
-- StoryData.lua - 剧情脚本数据
-- ============================================================================

local StoryData = {}

-- 角色头像路径
StoryData.Portraits = {
    jinling  = "image/portrait_jinling_20260322160730.png",
    yinling  = "image/portrait_yinling_20260322160742.png",
    silu     = "image/portrait_silu_20260322160745.png",
}

-- 角色名称颜色
StoryData.NameColors = {
    jinling  = { 245, 220, 120, 255 },  -- 金色
    yinling  = { 160, 140, 220, 255 },  -- 银紫色
    silu     = { 200, 180, 140, 255 },  -- 暖褐色
    narrator = { 180, 180, 180, 255 },  -- 旁白灰
}

-- 角色显示名称
StoryData.Names = {
    jinling  = "金灵",
    yinling  = "银铃",
    silu     = "司炉",
    narrator = "",
}

-- ============================================================================
-- 剧情序列定义
-- 每个 beat 有: type, speaker, text, bgImage, effect, delay
-- type: "dialogue" | "narration" | "effect"
-- effect: "flash" | "fade_in" | "fade_out" | nil
-- ============================================================================

--- 游戏开始前的过场剧情
StoryData.Prologue = {
    {
        type = "narration",
        text = "飞升!",
        bgImage = "image/scene_ascend_20260322160820.png",
        effect = "flash",
        delay = 2.0,
    },
    {
        type = "narration",
        text = "一阵强光之后，你来到了天宫。",
        effect = "fade_in",
        delay = 2.5,
    },
    {
        type = "narration",
        text = "经过一系列流程，你被分配到了兜率宫。",
        bgImage = "menu_bg",  -- 复用主菜单的兜率宫背景
        effect = "fade_in",
        delay = 2.5,
    },
    {
        type = "dialogue",
        speaker = "silu",
        text = "你就是新来的守鼎实习生吧？师父有要事不在宫里，吩咐我等要在他回来之前尽可能的补上丹药的缺口，来不及了，开始干吧!",
        delay = 0,  -- 等待点击
    },
}

--- 第一局开始时 - 金灵教程（第一回合开始前）
StoryData.Round1Start = {
    {
        type = "dialogue",
        speaker = "jinling",
        text = "谁都有第一次，记住炉内阴阳平衡很重要。你先试试看，让阳炎游走在八卦炉内。",
        delay = 0,
    },
}

--- 第一回合结束后（阳→阴切换前）
StoryData.Round1TurnEnd = {
    {
        type = "dialogue",
        speaker = "yinling",
        text = "要爆炸啦! 阴燃才是重点!",
        delay = 0,
    },
}

--- 第一局成功
StoryData.Round1Success = {
    {
        type = "dialogue",
        speaker = "jinling",
        text = "孺子可教。",
        delay = 0,
    },
    {
        type = "dialogue",
        speaker = "yinling",
        text = "马马虎虎运气~",
        delay = 0,
    },
}

--- 第一局失败（任何局失败通用）
StoryData.Round1Failure = {
    {
        type = "dialogue",
        speaker = "jinling",
        text = "可惜可惜。",
        delay = 0,
    },
    {
        type = "dialogue",
        speaker = "yinling",
        text = "还是换个实习生吧。",
        delay = 0,
    },
}

return StoryData
