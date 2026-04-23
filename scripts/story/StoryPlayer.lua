-- ============================================================================
-- StoryPlayer.lua - 剧情演出引擎
-- 支持：对话框、旁白、特效（闪白、渐入渐出）、背景图切换
-- ============================================================================

local UI = require("urhox-libs/UI")
local StoryData = require("story.StoryData")

local StoryPlayer = {}

-- 内部状态
local state_ = {
    active = false,
    beats = nil,         -- 当前剧情序列
    beatIndex = 0,       -- 当前 beat 索引
    timer = 0,           -- 计时器
    phase = "idle",      -- "idle" | "effect" | "text" | "waiting"
    effectTimer = 0,     -- 特效计时
    effectDuration = 0,  -- 特效总时长
    onComplete = nil,    -- 完成回调
    paused = false,      -- 暂停标记（等待玩家点击）

    -- NanoVG 图片句柄缓存
    imageHandles = {},
    imagesLoaded = {},

    -- 渲染状态
    fadeAlpha = 0,       -- 全屏遮罩透明度 (0~1)
    flashAlpha = 0,      -- 闪白透明度
    bgImage = nil,       -- 当前背景图 key
    currentText = "",    -- 当前显示文本
    currentSpeaker = nil,-- 当前说话角色
    textProgress = 0,    -- 打字机进度 (0~1)
    textSpeed = 40,      -- 每秒显示字符数
    showContinue = false,-- 显示"点击继续"提示
}

-- 菜单背景图句柄（外部设置）
local menuBgHandle_ = nil

--- 设置菜单背景图句柄（供 main.lua 共享）
function StoryPlayer.SetMenuBgHandle(handle)
    menuBgHandle_ = handle
end

--- 加载图片（延迟加载，返回 NanoVG handle）
local function LoadImage(nvg, path)
    if state_.imagesLoaded[path] then
        return state_.imageHandles[path]
    end
    local handle = nvgCreateImage(nvg, path, 0)
    state_.imageHandles[path] = handle
    state_.imagesLoaded[path] = true
    return handle
end

--- 开始播放剧情序列
---@param beats table 剧情 beat 序列
---@param onComplete function 播放完成后的回调
function StoryPlayer.Play(beats, onComplete)
    state_.active = true
    state_.beats = beats
    state_.beatIndex = 0
    state_.onComplete = onComplete
    state_.fadeAlpha = 0
    state_.flashAlpha = 0
    state_.currentText = ""
    state_.currentSpeaker = nil
    state_.textProgress = 0
    state_.showContinue = false
    state_.paused = false

    -- 进入第一个 beat
    StoryPlayer.NextBeat()
end

--- 是否正在播放
function StoryPlayer.IsActive()
    return state_.active
end

--- 前进到下一个 beat
function StoryPlayer.NextBeat()
    state_.beatIndex = state_.beatIndex + 1
    local beats = state_.beats

    if state_.beatIndex > #beats then
        -- 剧情结束
        state_.active = false
        state_.currentText = ""
        state_.currentSpeaker = nil
        state_.fadeAlpha = 0
        state_.flashAlpha = 0
        if state_.onComplete then
            state_.onComplete()
        end
        return
    end

    local beat = beats[state_.beatIndex]
    state_.paused = false
    state_.showContinue = false
    state_.textProgress = 0

    -- 设置背景
    if beat.bgImage then
        state_.bgImage = beat.bgImage
    end

    -- 处理特效
    if beat.effect == "flash" then
        state_.phase = "effect"
        state_.flashAlpha = 1.0
        state_.effectTimer = 0
        state_.effectDuration = 1.2
        state_.currentText = beat.text or ""
        state_.currentSpeaker = beat.speaker
    elseif beat.effect == "fade_in" then
        state_.phase = "effect"
        state_.fadeAlpha = 1.0
        state_.effectTimer = 0
        state_.effectDuration = 1.0
        state_.currentText = beat.text or ""
        state_.currentSpeaker = beat.speaker
    elseif beat.effect == "fade_out" then
        state_.phase = "effect"
        state_.fadeAlpha = 0
        state_.effectTimer = 0
        state_.effectDuration = 1.0
        state_.currentText = beat.text or ""
        state_.currentSpeaker = beat.speaker
    else
        state_.phase = "text"
        state_.currentText = beat.text or ""
        state_.currentSpeaker = beat.speaker
    end

    -- 自动延迟或等待点击
    if beat.delay and beat.delay > 0 then
        state_.timer = beat.delay
    else
        state_.timer = 0
        if state_.phase ~= "effect" then
            state_.paused = true  -- 等待点击
        end
    end
end

--- 计算 UTF-8 字符串的字符数（中文=1字符）
local function Utf8Len(str)
    local len = 0
    local i = 1
    local bytes = #str
    while i <= bytes do
        local b = string.byte(str, i)
        if b < 0x80 then
            i = i + 1
        elseif b < 0xE0 then
            i = i + 2
        elseif b < 0xF0 then
            i = i + 3
        else
            i = i + 4
        end
        len = len + 1
    end
    return len
end

--- 截取 UTF-8 字符串前 N 个字符
local function Utf8Sub(str, n)
    local count = 0
    local i = 1
    local bytes = #str
    while i <= bytes and count < n do
        local b = string.byte(str, i)
        if b < 0x80 then
            i = i + 1
        elseif b < 0xE0 then
            i = i + 2
        elseif b < 0xF0 then
            i = i + 3
        else
            i = i + 4
        end
        count = count + 1
    end
    return string.sub(str, 1, i - 1)
end

--- 每帧更新
function StoryPlayer.Update(dt)
    if not state_.active then return end
    if state_.paused then
        state_.showContinue = true
        -- 打字机效果
        if state_.textProgress < 1.0 then
            local totalChars = Utf8Len(state_.currentText)
            if totalChars > 0 then
                state_.textProgress = math.min(1.0,
                    state_.textProgress + dt * state_.textSpeed / totalChars)
            else
                state_.textProgress = 1.0
            end
        end
        return
    end

    -- 特效阶段
    if state_.phase == "effect" then
        state_.effectTimer = state_.effectTimer + dt
        local beat = state_.beats[state_.beatIndex]
        local ratio = state_.effectTimer / state_.effectDuration

        if beat.effect == "flash" then
            state_.flashAlpha = math.max(0, 1.0 - ratio * 1.5)
            if ratio >= 0.5 then
                state_.fadeAlpha = 0  -- 闪白后露出背景
            end
        elseif beat.effect == "fade_in" then
            state_.fadeAlpha = math.max(0, 1.0 - ratio)
        elseif beat.effect == "fade_out" then
            state_.fadeAlpha = math.min(1.0, ratio)
        end

        if state_.effectTimer >= state_.effectDuration then
            state_.phase = "text"
            if beat.effect == "flash" then
                state_.flashAlpha = 0
            end
            -- 特效结束后，如果有延迟则自动计时，否则等待点击
            if state_.timer > 0 then
                -- 将使用下方的 timer 逻辑
            else
                state_.paused = true
            end
        end
        return
    end

    -- 打字机效果
    if state_.textProgress < 1.0 then
        local totalChars = Utf8Len(state_.currentText)
        if totalChars > 0 then
            state_.textProgress = math.min(1.0,
                state_.textProgress + dt * state_.textSpeed / totalChars)
        else
            state_.textProgress = 1.0
        end
    end

    -- 自动延迟
    if state_.timer > 0 then
        state_.timer = state_.timer - dt
        if state_.timer <= 0 then
            StoryPlayer.NextBeat()
        end
    end
end

--- 处理点击/按键 → 前进
function StoryPlayer.HandleInput()
    if not state_.active then return false end

    -- 如果打字机未完成，先加速到完成
    if state_.textProgress < 1.0 then
        state_.textProgress = 1.0
        return true
    end

    -- 如果在等待点击，前进
    if state_.paused then
        StoryPlayer.NextBeat()
        return true
    end

    -- 如果有自动延迟，跳过
    if state_.timer > 0 then
        state_.timer = 0
        StoryPlayer.NextBeat()
        return true
    end

    return false
end

--- NanoVG 渲染（全屏覆盖）
function StoryPlayer.Render(nvg, screenW, screenH)
    if not state_.active then return end

    local fontFace = UI.Theme.FontFace("sans", "normal")

    -- 背景
    local bgHandle = nil
    if state_.bgImage then
        if state_.bgImage == "menu_bg" then
            bgHandle = menuBgHandle_
        else
            bgHandle = LoadImage(nvg, state_.bgImage)
        end
    end

    -- 绘制全屏黑底
    nvgBeginPath(nvg)
    nvgRect(nvg, 0, 0, screenW, screenH)
    nvgFillColor(nvg, nvgRGBA(10, 8, 16, 255))
    nvgFill(nvg)

    -- 绘制背景图
    if bgHandle and bgHandle > 0 then
        local imgPaint = nvgImagePattern(nvg, 0, 0, screenW, screenH, 0, bgHandle, 1.0)
        nvgBeginPath(nvg)
        nvgRect(nvg, 0, 0, screenW, screenH)
        nvgFillPaint(nvg, imgPaint)
        nvgFill(nvg)
    end

    -- 暗色叠加（让文字更可读）
    nvgBeginPath(nvg)
    nvgRect(nvg, 0, 0, screenW, screenH)
    nvgFillColor(nvg, nvgRGBA(10, 8, 16, 120))
    nvgFill(nvg)

    -- 渐隐遮罩
    if state_.fadeAlpha > 0 then
        local a = math.floor(state_.fadeAlpha * 255)
        nvgBeginPath(nvg)
        nvgRect(nvg, 0, 0, screenW, screenH)
        nvgFillColor(nvg, nvgRGBA(10, 8, 16, a))
        nvgFill(nvg)
    end

    -- 闪白
    if state_.flashAlpha > 0 then
        local a = math.floor(state_.flashAlpha * 255)
        nvgBeginPath(nvg)
        nvgRect(nvg, 0, 0, screenW, screenH)
        nvgFillColor(nvg, nvgRGBA(255, 240, 200, a))
        nvgFill(nvg)
    end

    -- 对话框区域（底部）
    if state_.currentText ~= "" then
        local beat = state_.beats[state_.beatIndex]
        if not beat then return end

        local boxH = 140
        local boxY = screenH - boxH - 16
        local boxX = 16
        local boxW = screenW - 32
        local padding = 16

        -- 对话类型
        if beat.type == "dialogue" and beat.speaker then
            -- 对话框背景
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, boxX, boxY, boxW, boxH, 12)
            nvgFillColor(nvg, nvgRGBA(20, 18, 28, 220))
            nvgFill(nvg)
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, boxX, boxY, boxW, boxH, 12)
            nvgStrokeColor(nvg, nvgRGBA(80, 70, 100, 120))
            nvgStrokeWidth(nvg, 1.5)
            nvgStroke(nvg)

            -- 角色头像
            local portrait = StoryData.Portraits[beat.speaker]
            local portraitSize = 80
            local portraitX = boxX + padding
            local portraitY = boxY + (boxH - portraitSize) / 2

            if portrait then
                local pHandle = LoadImage(nvg, portrait)
                if pHandle and pHandle > 0 then
                    -- 头像圆框背景
                    nvgBeginPath(nvg)
                    nvgCircle(nvg, portraitX + portraitSize / 2,
                        portraitY + portraitSize / 2, portraitSize / 2 + 3)
                    nvgFillColor(nvg, nvgRGBA(40, 35, 50, 255))
                    nvgFill(nvg)

                    -- 头像图片（圆形路径 + 图片纹理填充）
                    local pPaint = nvgImagePattern(nvg,
                        portraitX, portraitY,
                        portraitSize, portraitSize, 0, pHandle, 1.0)
                    nvgBeginPath(nvg)
                    nvgCircle(nvg, portraitX + portraitSize / 2,
                        portraitY + portraitSize / 2, portraitSize / 2)
                    nvgFillPaint(nvg, pPaint)
                    nvgFill(nvg)

                    -- 头像边框
                    nvgBeginPath(nvg)
                    nvgCircle(nvg, portraitX + portraitSize / 2,
                        portraitY + portraitSize / 2, portraitSize / 2)
                    local nameColor = StoryData.NameColors[beat.speaker] or { 200, 200, 200, 255 }
                    nvgStrokeColor(nvg, nvgRGBA(nameColor[1], nameColor[2], nameColor[3], 180))
                    nvgStrokeWidth(nvg, 2)
                    nvgStroke(nvg)
                end
            end

            -- 文字区域
            local textX = portraitX + portraitSize + padding
            local textW = boxW - portraitSize - padding * 3
            local textY = boxY + padding

            -- 角色名
            local nameColor = StoryData.NameColors[beat.speaker] or { 200, 200, 200, 255 }
            local name = StoryData.Names[beat.speaker] or ""
            nvgFontFace(nvg, fontFace)
            nvgFontSize(nvg, UI.Theme.FontSize(16))
            nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
            nvgFillColor(nvg, nvgRGBA(nameColor[1], nameColor[2], nameColor[3], nameColor[4]))
            nvgText(nvg, textX, textY, name)

            -- 对话文字（打字机效果）
            local totalChars = Utf8Len(state_.currentText)
            local showChars = math.floor(totalChars * state_.textProgress)
            local displayText = Utf8Sub(state_.currentText, showChars)

            nvgFontSize(nvg, UI.Theme.FontSize(13))
            nvgFillColor(nvg, nvgRGBA(220, 215, 210, 240))
            nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
            nvgTextBox(nvg, textX, textY + 28, textW, displayText)

        elseif beat.type == "narration" then
            -- 旁白：居中大字
            local totalChars = Utf8Len(state_.currentText)
            local showChars = math.floor(totalChars * state_.textProgress)
            local displayText = Utf8Sub(state_.currentText, showChars)

            nvgFontFace(nvg, fontFace)
            nvgFontSize(nvg, UI.Theme.FontSize(28))
            nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgFillColor(nvg, nvgRGBA(240, 230, 200, 240))
            nvgText(nvg, screenW / 2, screenH / 2, displayText)
        end

        -- 点击继续提示
        if state_.showContinue and state_.textProgress >= 1.0 then
            local blinkAlpha = math.floor((math.sin(state_.effectTimer * 4 + os.clock() * 4) * 0.5 + 0.5) * 180)
            nvgFontFace(nvg, fontFace)
            nvgFontSize(nvg, UI.Theme.FontSize(11))
            nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_BOTTOM)
            nvgFillColor(nvg, nvgRGBA(180, 170, 160, blinkAlpha))
            nvgText(nvg, screenW - 32, screenH - 20, "点击继续 >>")
        end
    end
end

--- NanoVG 渲染（游戏内叠加层 —— 仅对话框，不绘制全屏背景）
function StoryPlayer.RenderOverlay(nvg, screenW, screenH)
    if not state_.active then return end
    if state_.currentText == "" then return end

    local beat = state_.beats[state_.beatIndex]
    if not beat then return end

    local fontFace = UI.Theme.FontFace("sans", "normal")

    -- 半透明遮罩
    nvgBeginPath(nvg)
    nvgRect(nvg, 0, 0, screenW, screenH)
    nvgFillColor(nvg, nvgRGBA(10, 8, 16, 100))
    nvgFill(nvg)

    local boxH = 140
    local boxY = screenH - boxH - 16
    local boxX = 16
    local boxW = screenW - 32
    local padding = 16

    if beat.type == "dialogue" and beat.speaker then
        -- 对话框背景
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, boxX, boxY, boxW, boxH, 12)
        nvgFillColor(nvg, nvgRGBA(20, 18, 28, 230))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, boxX, boxY, boxW, boxH, 12)
        nvgStrokeColor(nvg, nvgRGBA(80, 70, 100, 120))
        nvgStrokeWidth(nvg, 1.5)
        nvgStroke(nvg)

        -- 角色头像
        local portrait = StoryData.Portraits[beat.speaker]
        local portraitSize = 80
        local portraitX = boxX + padding
        local portraitY = boxY + (boxH - portraitSize) / 2

        if portrait then
            local pHandle = LoadImage(nvg, portrait)
            if pHandle and pHandle > 0 then
                nvgBeginPath(nvg)
                nvgCircle(nvg, portraitX + portraitSize / 2,
                    portraitY + portraitSize / 2, portraitSize / 2 + 3)
                nvgFillColor(nvg, nvgRGBA(40, 35, 50, 255))
                nvgFill(nvg)

                local pPaint = nvgImagePattern(nvg,
                    portraitX, portraitY,
                    portraitSize, portraitSize, 0, pHandle, 1.0)
                nvgBeginPath(nvg)
                nvgCircle(nvg, portraitX + portraitSize / 2,
                    portraitY + portraitSize / 2, portraitSize / 2)
                nvgFillPaint(nvg, pPaint)
                nvgFill(nvg)

                nvgBeginPath(nvg)
                nvgCircle(nvg, portraitX + portraitSize / 2,
                    portraitY + portraitSize / 2, portraitSize / 2)
                local nameColor = StoryData.NameColors[beat.speaker] or { 200, 200, 200, 255 }
                nvgStrokeColor(nvg, nvgRGBA(nameColor[1], nameColor[2], nameColor[3], 180))
                nvgStrokeWidth(nvg, 2)
                nvgStroke(nvg)
            end
        end

        -- 文字区域
        local textX = portraitX + portraitSize + padding
        local textW = boxW - portraitSize - padding * 3
        local textY = boxY + padding

        -- 角色名
        local nameColor = StoryData.NameColors[beat.speaker] or { 200, 200, 200, 255 }
        local name = StoryData.Names[beat.speaker] or ""
        nvgFontFace(nvg, fontFace)
        nvgFontSize(nvg, UI.Theme.FontSize(16))
        nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
        nvgFillColor(nvg, nvgRGBA(nameColor[1], nameColor[2], nameColor[3], nameColor[4]))
        nvgText(nvg, textX, textY, name)

        -- 对话文字
        local totalChars = Utf8Len(state_.currentText)
        local showChars = math.floor(totalChars * state_.textProgress)
        local displayText = Utf8Sub(state_.currentText, showChars)

        nvgFontSize(nvg, UI.Theme.FontSize(13))
        nvgFillColor(nvg, nvgRGBA(220, 215, 210, 240))
        nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
        nvgTextBox(nvg, textX, textY + 28, textW, displayText)

    elseif beat.type == "narration" then
        -- 旁白：居中
        local totalChars = Utf8Len(state_.currentText)
        local showChars = math.floor(totalChars * state_.textProgress)
        local displayText = Utf8Sub(state_.currentText, showChars)

        nvgFontFace(nvg, fontFace)
        nvgFontSize(nvg, UI.Theme.FontSize(22))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(240, 230, 200, 240))
        nvgText(nvg, screenW / 2, screenH / 2, displayText)
    end

    -- 点击继续提示
    if state_.showContinue and state_.textProgress >= 1.0 then
        local blinkAlpha = math.floor((math.sin(os.clock() * 4) * 0.5 + 0.5) * 180)
        nvgFontFace(nvg, fontFace)
        nvgFontSize(nvg, UI.Theme.FontSize(11))
        nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_BOTTOM)
        nvgFillColor(nvg, nvgRGBA(180, 170, 160, blinkAlpha))
        nvgText(nvg, screenW - 32, screenH - 20, "点击继续 >>")
    end
end

return StoryPlayer
