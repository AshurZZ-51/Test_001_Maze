-- ============================================================================
-- main.lua - 平衡之炉 (Balance Furnace) 入口
-- 金灵(阳) 与 银铃(阴) 的平衡之旅
-- ============================================================================

local UI = require("urhox-libs/UI")
local CircularGrid = require("core.CircularGrid")
local MazeGenerator = require("core.MazeGenerator")
local YinYangController = require("player.YinYangController")
local ScoreCalculator = require("core.ScoreCalculator")
local MazeRendererMod = require("rendering.MazeRenderer")
local GameConfig = require("config.GameConfig")
local StoryPlayer = require("story.StoryPlayer")
local StoryData = require("story.StoryData")

-- ============================================================================
-- 全局状态
-- ============================================================================
local uiRoot_ = nil

local SCREEN_MENU    = "menu"
local SCREEN_STORY   = "story"
local SCREEN_PLAYING = "playing"
local SCREEN_RESULT  = "result"
local currentScreen_ = SCREEN_MENU

---@type table|nil
local grid_ = nil
---@type table|nil
local controller_ = nil
---@type table|nil
local mazeRenderer_ = nil
---@type table|nil
local validMoves_ = nil

local currentRound_ = 1
local roundScores_ = {}
local totalScore_ = 0
---@type table|nil
local lastResult_ = nil

local renderAreaX_ = 0
local renderAreaY_ = 0
local renderAreaW_ = 0
local renderAreaH_ = 0

local switchFlashTimer_ = 0
local switchFlashText_ = ""

-- 剧情系统状态
local storyPaused_ = false          -- 游戏中剧情暂停计时器
local round1FirstSwitchDone_ = false -- 第一局第一次切换是否已触发银铃对话

-- 主菜单动效状态
local menuTime_ = 0
-- NanoVG 图片句柄（延迟加载）
local bgImageHandle_ = nil
local bgImageLoaded_ = false

-- 仙气粒子系统
local menuParticles_ = {}
local PARTICLE_COUNT = 25

--- 初始化仙气粒子
local function InitParticles()
    menuParticles_ = {}
    for i = 1, PARTICLE_COUNT do
        menuParticles_[i] = {
            x = math.random() * 1000,
            y = math.random() * 600,
            vx = (math.random() - 0.5) * 12,
            vy = -math.random() * 8 - 4,
            size = math.random() * 3 + 1.5,
            alpha = math.random() * 0.4 + 0.1,
            life = math.random() * 6 + 3,
            maxLife = 0,
            isGold = math.random() > 0.4,
        }
        menuParticles_[i].maxLife = menuParticles_[i].life
    end
end

--- 更新粒子
local function UpdateParticles(dt, screenW, screenH)
    for _, p in ipairs(menuParticles_) do
        p.x = p.x + p.vx * dt
        p.y = p.y + p.vy * dt
        p.life = p.life - dt
        p.vx = p.vx + math.sin(menuTime_ * 1.5 + p.y * 0.01) * dt * 3

        if p.life <= 0 or p.y < -10 then
            p.x = math.random() * screenW
            p.y = screenH + math.random() * 20
            p.vx = (math.random() - 0.5) * 12
            p.vy = -math.random() * 8 - 4
            p.life = math.random() * 6 + 3
            p.maxLife = p.life
            p.alpha = math.random() * 0.4 + 0.1
            p.isGold = math.random() > 0.4
        end
    end
end

--- 绘制粒子
local function RenderParticles(nvg, ox, oy)
    for _, p in ipairs(menuParticles_) do
        local fadeRatio = p.life / p.maxLife
        local a = math.floor(p.alpha * fadeRatio * 255)
        if a > 0 then
            local r, g, b
            if p.isGold then
                r, g, b = 255, 210, 80
            else
                r, g, b = 160, 120, 240
            end
            nvgBeginPath(nvg)
            nvgCircle(nvg, ox + p.x, oy + p.y, p.size)
            nvgFillColor(nvg, nvgRGBA(r, g, b, a))
            nvgFill(nvg)

            local grad = nvgRadialGradient(nvg,
                ox + p.x, oy + p.y,
                p.size * 0.5, p.size * 3,
                nvgRGBA(r, g, b, math.floor(a * 0.3)),
                nvgRGBA(r, g, b, 0))
            nvgBeginPath(nvg)
            nvgCircle(nvg, ox + p.x, oy + p.y, p.size * 3)
            nvgFillPaint(nvg, grad)
            nvgFill(nvg)
        end
    end
end

-- ============================================================================
-- 生命周期
-- ============================================================================

function Start()
    graphics.windowTitle = "平衡之炉"

    UI.Init({
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
            }}
        },
        scale = UI.Scale.DEFAULT,
    })

    InitParticles()
    ShowMainMenu()

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")
    SubscribeToEvent("MouseButtonDown", "HandleMouseDown")

    print("=== 平衡之炉 启动 ===")
end

function Stop()
    UI.Shutdown()
end

-- ============================================================================
-- 主菜单
-- ============================================================================

function ShowMainMenu()
    currentScreen_ = SCREEN_MENU
    grid_ = nil
    controller_ = nil
    menuTime_ = 0

    local MenuBG = UI.Widget:Extend("MenuBG")

    function MenuBG:Init(props)
        props = props or {}
        props.width = "100%"
        props.height = "100%"
        props.position = "absolute"
        UI.Widget.Init(self, props)
    end

    function MenuBG:Render(nvg)
        local l = self:GetAbsoluteLayout()
        local w, h = l.w, l.h

        if not bgImageLoaded_ then
            bgImageHandle_ = nvgCreateImage(nvg,
                "image/menu_background_20260322135300.png", 0)
            bgImageLoaded_ = true
            StoryPlayer.SetMenuBgHandle(bgImageHandle_)
        end

        if bgImageHandle_ and bgImageHandle_ > 0 then
            local panRange = 60
            local panX = math.sin(menuTime_ * 0.15) * panRange
            local panY = math.cos(menuTime_ * 0.1) * (panRange * 0.3)

            local imgW = w + panRange * 2
            local imgH = h + panRange * 2
            local imgX = l.x - panRange + panX
            local imgY = l.y - panRange + panY

            local imgPaint = nvgImagePattern(nvg,
                imgX, imgY, imgW, imgH, 0, bgImageHandle_, 1.0)
            nvgBeginPath(nvg)
            nvgRect(nvg, l.x, l.y, w, h)
            nvgFillPaint(nvg, imgPaint)
            nvgFill(nvg)
        else
            nvgBeginPath(nvg)
            nvgRect(nvg, l.x, l.y, w, h)
            nvgFillColor(nvg, nvgRGBA(18, 16, 22, 255))
            nvgFill(nvg)
        end

        local darkGrad = nvgLinearGradient(nvg,
            l.x, l.y + h * 0.3, l.x, l.y + h,
            nvgRGBA(10, 8, 16, 0), nvgRGBA(10, 8, 16, 220))
        nvgBeginPath(nvg)
        nvgRect(nvg, l.x, l.y + h * 0.3, w, h * 0.7)
        nvgFillPaint(nvg, darkGrad)
        nvgFill(nvg)

        local topGrad = nvgLinearGradient(nvg,
            l.x, l.y, l.x, l.y + h * 0.2,
            nvgRGBA(10, 8, 16, 120), nvgRGBA(10, 8, 16, 0))
        nvgBeginPath(nvg)
        nvgRect(nvg, l.x, l.y, w, h * 0.2)
        nvgFillPaint(nvg, topGrad)
        nvgFill(nvg)

        RenderParticles(nvg, l.x, l.y)

        local beamCx = l.x + w * 0.5
        local beamTop = l.y + h * 0.15
        local beamBot = l.y + h * 0.75
        local beamW = 40 + math.sin(menuTime_ * 2) * 15

        local beamGrad = nvgLinearGradient(nvg,
            beamCx, beamBot, beamCx, beamTop,
            nvgRGBA(255, 200, 60, math.floor(30 + 15 * math.sin(menuTime_ * 3))),
            nvgRGBA(255, 200, 60, 0))
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, beamCx - beamW * 0.5, beamBot)
        nvgLineTo(nvg, beamCx - beamW * 0.15, beamTop)
        nvgLineTo(nvg, beamCx + beamW * 0.15, beamTop)
        nvgLineTo(nvg, beamCx + beamW * 0.5, beamBot)
        nvgClosePath(nvg)
        nvgFillPaint(nvg, beamGrad)
        nvgFill(nvg)
    end

    local btnW = 180

    uiRoot_ = UI.Panel {
        id = "menuRoot",
        width = "100%",
        height = "100%",
        children = {
            MenuBG {},
            UI.Panel {
                width = "100%",
                height = "100%",
                position = "absolute",
                justifyContent = "center",
                alignItems = "center",
                children = {
                    UI.Panel {
                        alignItems = "center",
                        gap = 12,
                        children = {
                            UI.Panel {
                                width = 320,
                                height = 160,
                                backgroundImage = "image/title_logo_20260322135231.png",
                                backgroundFit = "contain",
                            },
                            UI.Panel { height = 16 },
                            UI.Button {
                                text = "开始挑战",
                                variant = "primary",
                                width = btnW,
                                onClick = function(self)
                                    StartNewRun()
                                end,
                            },
                            UI.Button {
                                text = "继续游戏",
                                width = btnW,
                                fontColor = { 180, 170, 160, 180 },
                                onClick = function(self)
                                    print("继续游戏 - 功能开发中")
                                end,
                            },
                            UI.Button {
                                text = "数据统计",
                                width = btnW,
                                fontColor = { 180, 170, 160, 180 },
                                onClick = function(self)
                                    print("数据统计 - 功能开发中")
                                end,
                            },
                            UI.Button {
                                text = "成就图鉴",
                                width = btnW,
                                fontColor = { 180, 170, 160, 180 },
                                onClick = function(self)
                                    print("成就图鉴 - 功能开发中")
                                end,
                            },
                            UI.Panel {
                                width = 280,
                                padding = 12,
                                marginTop = 8,
                                backgroundColor = { 10, 8, 16, 160 },
                                borderRadius = 8,
                                gap = 4,
                                alignItems = "center",
                                children = {
                                    UI.Label {
                                        text = "操作: WASD/方向键/点击 | Z撤销",
                                        fontSize = 10,
                                        fontColor = { 130, 125, 120, 160 },
                                    },
                                    UI.Label {
                                        text = "每10秒切换操作对象，双方到达圆心获高分",
                                        fontSize = 10,
                                        fontColor = { 130, 125, 120, 160 },
                                    },
                                },
                            },
                        },
                    },
                },
            },
        },
    }

    UI.SetRoot(uiRoot_)
end

-- ============================================================================
-- 剧情流程控制
-- ============================================================================

--- 创建全屏剧情 Widget 覆盖层
local function BuildStoryUI()
    local StoryOverlay = UI.Widget:Extend("StoryOverlay")

    function StoryOverlay:Init(props)
        props = props or {}
        props.width = "100%"
        props.height = "100%"
        props.position = "absolute"
        UI.Widget.Init(self, props)
    end

    function StoryOverlay:Render(nvg)
        if not StoryPlayer.IsActive() then return end
        local l = self:GetAbsoluteLayout()
        StoryPlayer.Render(nvg, l.w, l.h)
    end

    uiRoot_ = UI.Panel {
        id = "storyRoot",
        width = "100%",
        height = "100%",
        backgroundColor = { 10, 8, 16, 255 },
        children = {
            StoryOverlay {},
        },
    }
    UI.SetRoot(uiRoot_)
end

--- 创建游戏内剧情叠加层（在游戏画面上方显示对话框）
local function BuildGameStoryOverlay()
    -- 在现有 GameCanvas 上叠加剧情层
    local GameCanvas = UI.Widget:Extend("GameCanvas")

    function GameCanvas:Init(props)
        props = props or {}
        props.width = "100%"
        props.height = "100%"
        props.backgroundColor = GameConfig.Colors.BG
        UI.Widget.Init(self, props)
    end

    function GameCanvas:Render(nvg)
        self:RenderFullBackground(nvg)
        if not grid_ or not mazeRenderer_ then return end

        local l = self:GetAbsoluteLayout()
        renderAreaX_ = l.x
        renderAreaY_ = l.y
        renderAreaW_ = l.w
        renderAreaH_ = l.h

        local hudHeight = 80
        local mazeAreaH = l.h - hudHeight
        MazeRendererMod.UpdateLayout(mazeRenderer_, grid_, l.w, mazeAreaH)
        MazeRendererMod.Render(mazeRenderer_, nvg, grid_, controller_,
            validMoves_, l.x, l.y + hudHeight)
        RenderHUD(nvg, l.x, l.y, l.w, hudHeight)

        if switchFlashTimer_ > 0 then
            RenderSwitchFlash(nvg, l.x, l.y + hudHeight, l.w, mazeAreaH)
        end

        -- 剧情叠加层（在游戏画面上方显示对话）
        if StoryPlayer.IsActive() then
            StoryPlayer.RenderOverlay(nvg, l.w, l.h)
        end
    end

    uiRoot_ = UI.Panel {
        id = "gameRoot",
        width = "100%",
        height = "100%",
        children = {
            GameCanvas {},
        },
    }
    UI.SetRoot(uiRoot_)
end

--- 开始新一轮游戏（先播放序幕剧情）
function StartNewRun()
    currentRound_ = 1
    roundScores_ = {}
    totalScore_ = 0
    round1FirstSwitchDone_ = false

    -- 进入全屏剧情模式
    currentScreen_ = SCREEN_STORY
    BuildStoryUI()

    -- 播放序幕
    StoryPlayer.Play(StoryData.Prologue, function()
        -- 序幕结束 → 播放第一局开场金灵教程
        StoryPlayer.Play(StoryData.Round1Start, function()
            -- 金灵教程结束 → 开始第一局
            ActualStartRound(1)
        end)
    end)
end

--- 实际开始局（剧情结束后调用）
function ActualStartRound(round)
    currentScreen_ = SCREEN_PLAYING
    switchFlashTimer_ = 0
    storyPaused_ = false

    local rc = MazeGenerator.GetRoundConfig(round)
    grid_ = MazeGenerator.Generate(rc.radius, rc.wallRatio, rc.seed)
    controller_ = YinYangController.Create(grid_)
    mazeRenderer_ = MazeRendererMod.Create(GameConfig.Grid.CELL_SIZE)
    validMoves_ = YinYangController.GetValidMoves(controller_)

    print(string.format("=== 第 %d 局开始 | 半径=%d 墙壁比=%.0f%% 地砖=%d ===",
        round, rc.radius, rc.wallRatio * 100, grid_.floorCount))

    BuildGameUI()
end

--- 非第一局直接开始（跳过剧情）
function StartRound(round)
    ActualStartRound(round)
end

--- 第一局第一次回合切换时触发银铃对话（游戏内叠加）
function TriggerRound1TurnEndStory()
    if round1FirstSwitchDone_ then return end
    round1FirstSwitchDone_ = true

    -- 暂停游戏计时，重建带有剧情叠加层的 UI
    storyPaused_ = true

    StoryPlayer.Play(StoryData.Round1TurnEnd, function()
        -- 银铃对话结束 → 恢复游戏
        storyPaused_ = false
    end)

    -- 重建 UI 以包含剧情叠加层
    BuildGameStoryOverlay()
end

--- 第一局结算后触发剧情
function TriggerRound1EndStory(result, afterStoryCallback)
    if currentRound_ ~= 1 then
        afterStoryCallback()
        return
    end

    local storyBeats = result.failed and StoryData.Round1Failure or StoryData.Round1Success
    currentScreen_ = SCREEN_STORY
    BuildStoryUI()

    StoryPlayer.Play(storyBeats, function()
        afterStoryCallback()
    end)
end

-- ============================================================================
-- 游戏界面
-- ============================================================================

function BuildGameUI()
    local GameCanvas = UI.Widget:Extend("GameCanvas")

    function GameCanvas:Init(props)
        props = props or {}
        props.width = "100%"
        props.height = "100%"
        props.backgroundColor = GameConfig.Colors.BG
        UI.Widget.Init(self, props)
    end

    function GameCanvas:Render(nvg)
        self:RenderFullBackground(nvg)
        if not grid_ or not mazeRenderer_ then return end

        local l = self:GetAbsoluteLayout()
        renderAreaX_ = l.x
        renderAreaY_ = l.y
        renderAreaW_ = l.w
        renderAreaH_ = l.h

        local hudHeight = 80
        local mazeAreaH = l.h - hudHeight
        MazeRendererMod.UpdateLayout(mazeRenderer_, grid_, l.w, mazeAreaH)

        MazeRendererMod.Render(mazeRenderer_, nvg, grid_, controller_,
            validMoves_, l.x, l.y + hudHeight)

        RenderHUD(nvg, l.x, l.y, l.w, hudHeight)

        if switchFlashTimer_ > 0 then
            RenderSwitchFlash(nvg, l.x, l.y + hudHeight, l.w, mazeAreaH)
        end
    end

    uiRoot_ = UI.Panel {
        id = "gameRoot",
        width = "100%",
        height = "100%",
        children = {
            GameCanvas {},
        },
    }

    UI.SetRoot(uiRoot_)
end

-- ============================================================================
-- HUD 绘制
-- ============================================================================

function RenderHUD(nvg, x, y, w, h)
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    nvgFillColor(nvg, nvgRGBA(25, 22, 32, 230))
    nvgFill(nvg)

    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x, y + h)
    nvgLineTo(nvg, x + w, y + h)
    nvgStrokeColor(nvg, nvgRGBA(80, 70, 100, 100))
    nvgStrokeWidth(nvg, 1)
    nvgStroke(nvg)

    if not controller_ then return end

    local fontFace = UI.Theme.FontFace("sans", "normal")
    local yangName = GameConfig.Names.YANG
    local yinName = GameConfig.Names.YIN

    nvgFontFace(nvg, fontFace)
    nvgFontSize(nvg, UI.Theme.FontSize(12))
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(180, 170, 160, 200))
    nvgText(nvg, x + 12, y + 16,
        string.format("第 %d/%d 局", currentRound_, GameConfig.Run.TOTAL_ROUNDS))

    nvgFontSize(nvg, UI.Theme.FontSize(11))
    nvgFillColor(nvg, nvgRGBA(140, 130, 120, 160))
    nvgText(nvg, x + 12, y + 34, string.format("回合 %d", controller_.turnCount))
    nvgText(nvg, x + 12, y + 52, string.format("总分: %d", totalScore_))

    if controller_.isFinalTurn then
        nvgFontSize(nvg, UI.Theme.FontSize(11))
        nvgFillColor(nvg, nvgRGBA(240, 180, 60, 255))
        nvgText(nvg, x + 12, y + 68, "最终回合!")
    end

    local timerCenterX = x + w / 2
    local remaining = math.max(0, controller_.turnTimer)
    local timerText = string.format("%.1f", remaining)

    if controller_.isWarning then
        local flash = math.sin(remaining * 8) > 0
        local wc = GameConfig.Colors.WARNING
        if flash then
            nvgFontSize(nvg, UI.Theme.FontSize(28))
            nvgFillColor(nvg, nvgRGBA(wc[1], wc[2], wc[3], 255))
        else
            nvgFontSize(nvg, UI.Theme.FontSize(24))
            nvgFillColor(nvg, nvgRGBA(wc[1], wc[2], wc[3], 150))
        end
    else
        nvgFontSize(nvg, UI.Theme.FontSize(22))
        nvgFillColor(nvg, nvgRGBA(220, 220, 220, 220))
    end
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgText(nvg, timerCenterX, y + 6, timerText)

    local activeName = YinYangController.GetForceName(controller_.activeForce)
    local isYang = controller_.activeForce == "yang"
    local nameColor = isYang and GameConfig.Colors.YANG_MARKER or GameConfig.Colors.YIN_MARKER
    nvgFontSize(nvg, UI.Theme.FontSize(15))
    nvgFillColor(nvg, nvgRGBA(nameColor[1], nameColor[2], nameColor[3], 255))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgText(nvg, timerCenterX, y + 34, activeName .. " 行动中")

    local barW = math.min(220, w * 0.35)
    local barH = 14
    local barX = x + (w - barW) / 2
    local barY = y + 56

    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, barX, barY, barW, barH, 4)
    nvgFillColor(nvg, nvgRGBA(50, 45, 60, 200))
    nvgFill(nvg)

    local totalClaimed = controller_.yinCount + controller_.yangCount
    if totalClaimed > 0 then
        local yangRatio = controller_.yangCount / totalClaimed
        local yangW = barW * yangRatio

        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, barX, barY, yangW, barH, 4)
        local ac = GameConfig.Colors.YANG
        nvgFillColor(nvg, nvgRGBA(ac[1], ac[2], ac[3], 230))
        nvgFill(nvg)

        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, barX + yangW, barY, barW - yangW, barH, 4)
        local yc = GameConfig.Colors.YIN
        nvgFillColor(nvg, nvgRGBA(yc[1] + 30, yc[2] + 20, yc[3] + 50, 230))
        nvgFill(nvg)

        nvgBeginPath(nvg)
        nvgMoveTo(nvg, barX + barW / 2, barY - 2)
        nvgLineTo(nvg, barX + barW / 2, barY + barH + 2)
        nvgStrokeColor(nvg, nvgRGBA(255, 220, 80, 150))
        nvgStrokeWidth(nvg, 1.5)
        nvgStroke(nvg)
    end

    nvgFontSize(nvg, UI.Theme.FontSize(11))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(240, 220, 180, 255))
    nvgText(nvg, barX - 25, barY + barH / 2, tostring(controller_.yangCount))
    nvgFillColor(nvg, nvgRGBA(160, 140, 220, 255))
    nvgText(nvg, barX + barW + 25, barY + barH / 2, tostring(controller_.yinCount))

    nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    local diff = math.abs(controller_.yinCount - controller_.yangCount)
    nvgFontSize(nvg, UI.Theme.FontSize(13))
    if diff == 0 then
        nvgFillColor(nvg, nvgRGBA(100, 220, 100, 255))
        nvgText(nvg, x + w - 12, y + 16, "完美平衡!")
    elseif diff <= 10 then
        nvgFillColor(nvg, nvgRGBA(180, 200, 160, 200))
        nvgText(nvg, x + w - 12, y + 16, string.format("差值: %d", diff))
    elseif diff <= 15 then
        nvgFillColor(nvg, nvgRGBA(240, 180, 60, 255))
        nvgText(nvg, x + w - 12, y + 16, string.format("差值: %d", diff))
    else
        nvgFillColor(nvg, nvgRGBA(240, 80, 80, 255))
        nvgText(nvg, x + w - 12, y + 16, string.format("差值: %d!", diff))
    end

    nvgFontSize(nvg, UI.Theme.FontSize(10))
    local yangStatus = controller_.yangReachedCenter and "已到达" or "未到达"
    local yinStatus = controller_.yinReachedCenter and "已到达" or "未到达"
    local yangSC = controller_.yangReachedCenter and {100,220,100,200} or {140,130,120,140}
    local yinSC = controller_.yinReachedCenter and {100,220,100,200} or {140,130,120,140}
    nvgFillColor(nvg, nvgRGBA(yangSC[1], yangSC[2], yangSC[3], yangSC[4]))
    nvgText(nvg, x + w - 12, y + 36, yangName .. " " .. yangStatus)
    nvgFillColor(nvg, nvgRGBA(yinSC[1], yinSC[2], yinSC[3], yinSC[4]))
    nvgText(nvg, x + w - 12, y + 52, yinName .. " " .. yinStatus)

    if grid_ then
        local coveredTotal = controller_.yinCount + controller_.yangCount
        local rate = grid_.floorCount > 0 and (coveredTotal / grid_.floorCount * 100) or 0
        nvgFillColor(nvg, nvgRGBA(140, 130, 120, 160))
        nvgText(nvg, x + w - 12, y + 68, string.format("覆盖: %.0f%%", rate))
    end
end

function RenderSwitchFlash(nvg, x, y, w, h)
    local alpha = math.floor(switchFlashTimer_ / 1.0 * 180)
    if alpha <= 0 then return end

    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    nvgFillColor(nvg, nvgRGBA(20, 18, 28, math.min(alpha, 120)))
    nvgFill(nvg)

    local fontFace = UI.Theme.FontFace("sans", "normal")
    nvgFontFace(nvg, fontFace)
    nvgFontSize(nvg, UI.Theme.FontSize(24))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(255, 240, 200, math.min(alpha * 2, 255)))
    nvgText(nvg, x + w / 2, y + h / 2, switchFlashText_)
end

-- ============================================================================
-- 结算界面
-- ============================================================================

function ShowResult(result)
    currentScreen_ = SCREEN_RESULT
    lastResult_ = result

    local resultColor
    if result.failed then
        resultColor = { 240, 80, 80, 255 }
    elseif result.completionRate >= 1.0 and result.difference == 0 then
        resultColor = { 255, 220, 80, 255 }
    elseif result.completionRate >= 0.8 then
        resultColor = { 100, 220, 100, 255 }
    else
        resultColor = { 180, 200, 160, 255 }
    end

    local isRunEnd = result.failed or currentRound_ >= GameConfig.Run.TOTAL_ROUNDS
    local btnText = result.failed and "返回主菜单"
        or (isRunEnd and "查看总分" or "下一局")

    local yangName = GameConfig.Names.YANG
    local yinName = GameConfig.Names.YIN

    local detailChildren = {
        UI.Label {
            text = string.format("%s: %d格  |  %s: %d格  |  差值: %d",
                yangName, result.yangCount, yinName, result.yinCount, result.difference),
            fontSize = 12, fontColor = { 180, 170, 160, 220 }, textAlign = "center",
        },
        UI.Label {
            text = string.format("覆盖率: %.0f%% (x%.1f)",
                result.completionRate * 100, result.completionCoeff),
            fontSize = 12, fontColor = { 180, 170, 160, 220 }, textAlign = "center",
        },
        UI.Label {
            text = string.format("回合数: %d (x%d)", result.turnCount, result.turnCoeff),
            fontSize = 12, fontColor = { 180, 170, 160, 220 }, textAlign = "center",
        },
    }

    if not result.failed then
        detailChildren[#detailChildren + 1] = UI.Label {
            text = string.format("基础分: %d + 平衡分: %d",
                result.baseScore, result.balanceScore),
            fontSize = 12, fontColor = { 180, 170, 160, 220 }, textAlign = "center",
        }
        if result.halfPenalty then
            detailChildren[#detailChildren + 1] = UI.Label {
                text = "一方未到达圆心，分数减半!",
                fontSize = 12, fontColor = { 240, 180, 60, 255 }, textAlign = "center",
            }
        end
    end

    detailChildren[#detailChildren + 1] = UI.Label {
        text = result.failed and "本局得分: 0"
            or string.format("本局得分: %d", result.score),
        fontSize = 14, fontColor = { 220, 200, 160, 255 }, textAlign = "center",
    }
    detailChildren[#detailChildren + 1] = UI.Label {
        text = string.format("累计总分: %d", totalScore_),
        fontSize = 13, fontColor = { 160, 150, 140, 180 }, textAlign = "center",
    }

    local titleText = result.failed and "阴阳失衡!" or
        (result.completionRate >= 1.0 and result.difference == 0 and "完美通关!" or "关卡完成")

    uiRoot_ = UI.Panel {
        id = "resultRoot",
        width = "100%", height = "100%",
        backgroundColor = GameConfig.Colors.BG,
        justifyContent = "center", alignItems = "center",
        children = {
            UI.Panel {
                width = "90%", maxWidth = 400,
                padding = 32, gap = 14,
                backgroundColor = { 30, 28, 38, 240 },
                borderRadius = 16, borderWidth = 1,
                borderColor = { 80, 70, 100, 100 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = string.format("第 %d 局结算", currentRound_),
                        fontSize = 14, fontColor = { 160, 150, 140, 180 },
                    },
                    UI.Label { text = titleText, fontSize = 28, fontColor = resultColor },
                    UI.Panel {
                        width = "100%", padding = 12, gap = 6,
                        backgroundColor = { 20, 18, 28, 200 }, borderRadius = 8,
                        children = detailChildren,
                    },
                    UI.Button {
                        text = btnText, variant = "primary", width = 200, marginTop = 8,
                        onClick = function(self)
                            if result.failed then
                                ShowMainMenu()
                            elseif currentRound_ >= GameConfig.Run.TOTAL_ROUNDS then
                                ShowRunSummary()
                            else
                                currentRound_ = currentRound_ + 1
                                StartRound(currentRound_)
                            end
                        end,
                    },
                },
            },
        },
    }

    UI.SetRoot(uiRoot_)
end

function ShowRunSummary()
    currentScreen_ = SCREEN_RESULT

    local scoreChildren = {}
    for i, s in ipairs(roundScores_) do
        local label = s.failed and "失败" or string.format("%d分", s.score)
        scoreChildren[#scoreChildren + 1] = UI.Label {
            text = string.format("第 %d 局: %s", i, label),
            fontSize = 13, fontColor = { 180, 170, 160, 220 }, textAlign = "center",
        }
    end

    uiRoot_ = UI.Panel {
        id = "summaryRoot",
        width = "100%", height = "100%",
        backgroundColor = GameConfig.Colors.BG,
        justifyContent = "center", alignItems = "center",
        children = {
            UI.Panel {
                width = "90%", maxWidth = 380,
                padding = 32, gap = 16,
                backgroundColor = { 30, 28, 38, 240 },
                borderRadius = 16, borderWidth = 1,
                borderColor = { 80, 70, 100, 100 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = "挑战完成!", fontSize = 24,
                        fontColor = { 255, 220, 80, 255 },
                    },
                    UI.Panel {
                        width = "100%", padding = 12, gap = 6,
                        backgroundColor = { 20, 18, 28, 200 }, borderRadius = 8,
                        children = scoreChildren,
                    },
                    UI.Label {
                        text = string.format("总分: %d", totalScore_),
                        fontSize = 20, fontColor = { 220, 200, 160, 255 },
                    },
                    UI.Button {
                        text = "返回主菜单", variant = "primary", width = 200, marginTop = 8,
                        onClick = function(self) ShowMainMenu() end,
                    },
                },
            },
        },
    }

    UI.SetRoot(uiRoot_)
end

-- ============================================================================
-- 游戏逻辑
-- ============================================================================

local function DoMove(direction)
    if currentScreen_ ~= SCREEN_PLAYING then return end
    if storyPaused_ then return end
    if not controller_ or controller_.isComplete then return end

    local success = YinYangController.ExecuteMove(controller_, direction)
    if success then
        validMoves_ = YinYangController.GetValidMoves(controller_)
        if controller_.isComplete then
            FinishLevel()
        end
    end
end

function FinishLevel()
    if not controller_ or not grid_ then return end

    local result = ScoreCalculator.Calculate(
        controller_.yinCount, controller_.yangCount,
        grid_.floorCount, controller_.turnCount,
        controller_.yinReachedCenter, controller_.yangReachedCenter)

    if not result.failed then
        totalScore_ = totalScore_ + result.score
    end
    roundScores_[#roundScores_ + 1] = result

    print(string.format(
        "=== 第 %d 局结束 | %s=%d %s=%d 差=%d | 覆盖%.0f%% | 回合%d | %s %d分 ===",
        currentRound_,
        GameConfig.Names.YANG, result.yangCount,
        GameConfig.Names.YIN, result.yinCount,
        result.difference, result.completionRate * 100,
        result.turnCount, result.failed and "失败" or "完成", result.score))

    -- 第一局先播放剧情再显示结算
    TriggerRound1EndStory(result, function()
        ShowResult(result)
    end)
end

-- ============================================================================
-- 事件处理
-- ============================================================================

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- 主菜单动效
    if currentScreen_ == SCREEN_MENU then
        menuTime_ = menuTime_ + dt
        local screenW = graphics:GetWidth() / graphics:GetDPR()
        local screenH = graphics:GetHeight() / graphics:GetDPR()
        UpdateParticles(dt, screenW, screenH)
    end

    -- 剧情更新
    if StoryPlayer.IsActive() then
        StoryPlayer.Update(dt)
    end

    if mazeRenderer_ then
        MazeRendererMod.Update(mazeRenderer_, dt)
    end

    if switchFlashTimer_ > 0 then
        switchFlashTimer_ = switchFlashTimer_ - dt
    end

    -- 仅在非暂停时更新游戏计时器
    if currentScreen_ == SCREEN_PLAYING and not storyPaused_
       and controller_ and not controller_.isComplete then
        local event = YinYangController.UpdateTimer(controller_, dt)

        if event == "switch" or event == "skip_switch" then
            validMoves_ = YinYangController.GetValidMoves(controller_)
            local name = YinYangController.GetForceName(controller_.activeForce)
            switchFlashText_ = name .. " 的回合"
            switchFlashTimer_ = 1.0

            -- 第一局第一次切换（阳→阴）时触发银铃教程
            if currentRound_ == 1 and not round1FirstSwitchDone_
               and controller_.activeForce == "yin" then
                TriggerRound1TurnEndStory()
            end
        elseif event == "level_end" then
            FinishLevel()
        end
    end
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()

    -- 剧情播放中，按键推进剧情
    if StoryPlayer.IsActive() then
        if key == KEY_RETURN or key == KEY_SPACE then
            StoryPlayer.HandleInput()
        end
        return
    end

    if currentScreen_ == SCREEN_PLAYING then
        if storyPaused_ then return end
        if key == KEY_W or key == KEY_UP then DoMove("up")
        elseif key == KEY_S or key == KEY_DOWN then DoMove("down")
        elseif key == KEY_A or key == KEY_LEFT then DoMove("left")
        elseif key == KEY_D or key == KEY_RIGHT then DoMove("right")
        elseif key == KEY_Z then
            if controller_ and not controller_.isComplete then
                if YinYangController.Undo(controller_) then
                    validMoves_ = YinYangController.GetValidMoves(controller_)
                end
            end
        elseif key == KEY_ESCAPE then ShowMainMenu()
        end
    elseif currentScreen_ == SCREEN_MENU then
        if key == KEY_RETURN or key == KEY_SPACE then StartNewRun() end
    end
end

---@param eventType string
---@param eventData MouseButtonDownEventData
function HandleMouseDown(eventType, eventData)
    local button = eventData["Button"]:GetInt()
    if button ~= MOUSEB_LEFT then return end

    -- 剧情播放中，点击推进剧情
    if StoryPlayer.IsActive() then
        StoryPlayer.HandleInput()
        return
    end

    if currentScreen_ ~= SCREEN_PLAYING then return end
    if storyPaused_ then return end
    if not controller_ or controller_.isComplete then return end
    if not mazeRenderer_ or not grid_ then return end

    local mouseX = eventData["X"]:GetInt()
    local mouseY = eventData["Y"]:GetInt()
    local dpr = graphics:GetDPR()
    mouseX = mouseX / dpr
    mouseY = mouseY / dpr

    local hudHeight = 80
    local gx, gy = MazeRendererMod.ScreenToGrid(
        mazeRenderer_, grid_, mouseX, mouseY,
        renderAreaX_, renderAreaY_ + hudHeight)

    if gx and gy then
        local direction = YinYangController.GridPosToDirection(controller_, gx, gy)
        if direction then DoMove(direction) end
    end
end
