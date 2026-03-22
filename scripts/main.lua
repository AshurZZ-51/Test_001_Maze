-- ============================================================================
-- main.lua - 阴阳迷宫 (Yin-Yang Maze) 入口
-- 金灵(阳) 与 银铃(阴) 的平衡之旅
-- ============================================================================

local UI = require("urhox-libs/UI")
local CircularGrid = require("core.CircularGrid")
local MazeGenerator = require("core.MazeGenerator")
local YinYangController = require("player.YinYangController")
local ScoreCalculator = require("core.ScoreCalculator")
local MazeRendererMod = require("rendering.MazeRenderer")
local GameConfig = require("config.GameConfig")

-- ============================================================================
-- 全局状态
-- ============================================================================
local uiRoot_ = nil

local SCREEN_MENU    = "menu"
local SCREEN_PLAYING = "playing"
local SCREEN_RESULT  = "result"
local currentScreen_ = SCREEN_MENU

-- 当前局游戏状态
---@type table|nil
local grid_ = nil
---@type table|nil
local controller_ = nil
---@type table|nil
local mazeRenderer_ = nil
---@type table|nil
local validMoves_ = nil

-- 运行状态
local currentRound_ = 1
local roundScores_ = {}
local totalScore_ = 0
---@type table|nil
local lastResult_ = nil

-- 渲染区域
local renderAreaX_ = 0
local renderAreaY_ = 0
local renderAreaW_ = 0
local renderAreaH_ = 0

-- 切换闪烁效果
local switchFlashTimer_ = 0
local switchFlashText_ = ""

-- ============================================================================
-- 生命周期
-- ============================================================================

function Start()
    graphics.windowTitle = "阴阳迷宫"

    UI.Init({
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
            }}
        },
        scale = UI.Scale.DEFAULT,
    })

    ShowMainMenu()

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")
    SubscribeToEvent("MouseButtonDown", "HandleMouseDown")

    print("=== 阴阳迷宫 启动 ===")
end

function Stop()
    UI.Shutdown()
end

-- ============================================================================
-- 屏幕管理
-- ============================================================================

function ShowMainMenu()
    currentScreen_ = SCREEN_MENU
    grid_ = nil
    controller_ = nil

    local yangName = GameConfig.Names.YANG
    local yinName = GameConfig.Names.YIN

    uiRoot_ = UI.Panel {
        id = "root",
        width = "100%",
        height = "100%",
        backgroundColor = GameConfig.Colors.BG,
        justifyContent = "center",
        alignItems = "center",
        children = {
            UI.Panel {
                width = "90%",
                maxWidth = 400,
                padding = 40,
                gap = 20,
                backgroundColor = { 30, 28, 38, 240 },
                borderRadius = 16,
                borderWidth = 1,
                borderColor = { 80, 70, 100, 100 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = "阴阳迷宫",
                        fontSize = 32,
                        fontColor = { 220, 200, 160, 255 },
                    },
                    UI.Label {
                        text = yangName .. " 与 " .. yinName .. " 的平衡之旅",
                        fontSize = 14,
                        fontColor = { 160, 150, 140, 180 },
                    },
                    UI.Panel { height = 20 },
                    UI.Button {
                        text = "开始挑战",
                        variant = "primary",
                        width = 200,
                        onClick = function(self)
                            StartNewRun()
                        end,
                    },
                    UI.Panel {
                        width = "100%",
                        padding = 16,
                        marginTop = 10,
                        backgroundColor = { 20, 18, 28, 200 },
                        borderRadius = 8,
                        gap = 6,
                        children = {
                            UI.Label {
                                text = "玩法说明",
                                fontSize = 13,
                                fontColor = { 200, 180, 140, 255 },
                            },
                            UI.Label {
                                text = "每10秒切换" .. yangName .. "/" .. yinName .. "，回合内连续移动",
                                fontSize = 12,
                                fontColor = { 160, 155, 150, 200 },
                            },
                            UI.Label {
                                text = "双方都到达圆心获得最高分，仅一方到达分数减半",
                                fontSize = 12,
                                fontColor = { 160, 155, 150, 200 },
                            },
                            UI.Label {
                                text = "覆盖率越高、双方格子差越小、回合数越少 = 高分",
                                fontSize = 12,
                                fontColor = { 160, 155, 150, 200 },
                            },
                            UI.Label {
                                text = "操作: WASD/方向键/点击相邻格 | Z撤销(本回合)",
                                fontSize = 11,
                                fontColor = { 130, 125, 120, 180 },
                            },
                        },
                    },
                },
            },
        },
    }

    UI.SetRoot(uiRoot_)
end

function StartNewRun()
    currentRound_ = 1
    roundScores_ = {}
    totalScore_ = 0
    StartRound(currentRound_)
end

function StartRound(round)
    currentScreen_ = SCREEN_PLAYING
    switchFlashTimer_ = 0

    -- 生成迷宫
    local rc = MazeGenerator.GetRoundConfig(round)
    grid_ = MazeGenerator.Generate(rc.radius, rc.wallRatio, rc.seed)

    -- 创建控制器
    controller_ = YinYangController.Create(grid_)

    -- 创建渲染器
    mazeRenderer_ = MazeRendererMod.Create(GameConfig.Grid.CELL_SIZE)

    -- 计算可移动位置
    validMoves_ = YinYangController.GetValidMoves(controller_)

    print(string.format("=== 第 %d 局开始 | 半径=%d 墙壁比=%.0f%% 地砖=%d ===",
        round, rc.radius, rc.wallRatio * 100, grid_.floorCount))

    BuildGameUI()
end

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

        -- 渲染迷宫
        MazeRendererMod.Render(mazeRenderer_, nvg, grid_, controller_,
            validMoves_, l.x, l.y + hudHeight)

        -- 渲染 HUD
        RenderHUD(nvg, l.x, l.y, l.w, hudHeight)

        -- 切换闪烁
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

--- 绘制 HUD
function RenderHUD(nvg, x, y, w, h)
    -- HUD 背景
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    nvgFillColor(nvg, nvgRGBA(25, 22, 32, 230))
    nvgFill(nvg)

    -- 底部分隔线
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

    -- ===== 左侧：局数 & 回合信息 =====
    nvgFontFace(nvg, fontFace)
    nvgFontSize(nvg, UI.Theme.FontSize(12))
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(180, 170, 160, 200))
    nvgText(nvg, x + 12, y + 16,
        string.format("第 %d/%d 局", currentRound_, GameConfig.Run.TOTAL_ROUNDS))

    nvgFontSize(nvg, UI.Theme.FontSize(11))
    nvgFillColor(nvg, nvgRGBA(140, 130, 120, 160))
    nvgText(nvg, x + 12, y + 34,
        string.format("回合 %d", controller_.turnCount))

    -- 总分
    nvgText(nvg, x + 12, y + 52,
        string.format("总分: %d", totalScore_))

    -- 最终回合提示
    if controller_.isFinalTurn then
        nvgFontSize(nvg, UI.Theme.FontSize(11))
        nvgFillColor(nvg, nvgRGBA(240, 180, 60, 255))
        nvgText(nvg, x + 12, y + 68, "最终回合!")
    end

    -- ===== 中上：倒计时 =====
    local timerCenterX = x + w / 2
    local remaining = math.max(0, controller_.turnTimer)
    local timerText = string.format("%.1f", remaining)

    -- 警告状态下闪烁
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

    -- 当前操作方名称
    local activeName = YinYangController.GetForceName(controller_.activeForce)
    local isYang = controller_.activeForce == "yang"
    local nameColor = isYang and GameConfig.Colors.YANG_MARKER or GameConfig.Colors.YIN_MARKER
    nvgFontSize(nvg, UI.Theme.FontSize(15))
    nvgFillColor(nvg, nvgRGBA(nameColor[1], nameColor[2], nameColor[3], 255))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgText(nvg, timerCenterX, y + 34, activeName .. " 行动中")

    -- ===== 中下：平衡条 =====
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

        -- 金灵条（左侧）
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, barX, barY, yangW, barH, 4)
        local ac = GameConfig.Colors.YANG
        nvgFillColor(nvg, nvgRGBA(ac[1], ac[2], ac[3], 230))
        nvgFill(nvg)

        -- 银铃条（右侧）
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, barX + yangW, barY, barW - yangW, barH, 4)
        local yc = GameConfig.Colors.YIN
        nvgFillColor(nvg, nvgRGBA(yc[1] + 30, yc[2] + 20, yc[3] + 50, 230))
        nvgFill(nvg)

        -- 中心标记
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, barX + barW / 2, barY - 2)
        nvgLineTo(nvg, barX + barW / 2, barY + barH + 2)
        nvgStrokeColor(nvg, nvgRGBA(255, 220, 80, 150))
        nvgStrokeWidth(nvg, 1.5)
        nvgStroke(nvg)
    end

    -- 数字标注
    nvgFontSize(nvg, UI.Theme.FontSize(11))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    nvgFillColor(nvg, nvgRGBA(240, 220, 180, 255))
    nvgText(nvg, barX - 25, barY + barH / 2,
        tostring(controller_.yangCount))

    nvgFillColor(nvg, nvgRGBA(160, 140, 220, 255))
    nvgText(nvg, barX + barW + 25, barY + barH / 2,
        tostring(controller_.yinCount))

    -- ===== 右侧：差值 & 到达状态 =====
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

    -- 到达状态
    nvgFontSize(nvg, UI.Theme.FontSize(10))
    local yangStatus = controller_.yangReachedCenter and "已到达" or "未到达"
    local yinStatus = controller_.yinReachedCenter and "已到达" or "未到达"
    local yangSC = controller_.yangReachedCenter and {100, 220, 100, 200} or {140, 130, 120, 140}
    local yinSC = controller_.yinReachedCenter and {100, 220, 100, 200} or {140, 130, 120, 140}
    nvgFillColor(nvg, nvgRGBA(yangSC[1], yangSC[2], yangSC[3], yangSC[4]))
    nvgText(nvg, x + w - 12, y + 36,
        yangName .. " " .. yangStatus)
    nvgFillColor(nvg, nvgRGBA(yinSC[1], yinSC[2], yinSC[3], yinSC[4]))
    nvgText(nvg, x + w - 12, y + 52,
        yinName .. " " .. yinStatus)

    -- 覆盖率
    if grid_ then
        local coveredTotal = controller_.yinCount + controller_.yangCount
        local rate = grid_.floorCount > 0 and (coveredTotal / grid_.floorCount * 100) or 0
        nvgFillColor(nvg, nvgRGBA(140, 130, 120, 160))
        nvgText(nvg, x + w - 12, y + 68,
            string.format("覆盖: %.0f%%", rate))
    end
end

--- 切换闪烁效果
function RenderSwitchFlash(nvg, x, y, w, h)
    local alpha = math.floor(switchFlashTimer_ / 1.0 * 180)
    if alpha <= 0 then return end

    -- 半透明遮罩
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    nvgFillColor(nvg, nvgRGBA(20, 18, 28, math.min(alpha, 120)))
    nvgFill(nvg)

    -- 文字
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

    -- 构建详情
    local detailChildren = {
        UI.Label {
            text = string.format(
                "%s: %d格  |  %s: %d格  |  差值: %d",
                yangName, result.yangCount,
                yinName, result.yinCount,
                result.difference),
            fontSize = 12,
            fontColor = { 180, 170, 160, 220 },
            textAlign = "center",
        },
        UI.Label {
            text = string.format("覆盖率: %.0f%% (x%.1f)", result.completionRate * 100, result.completionCoeff),
            fontSize = 12,
            fontColor = { 180, 170, 160, 220 },
            textAlign = "center",
        },
        UI.Label {
            text = string.format("回合数: %d (x%d)", result.turnCount, result.turnCoeff),
            fontSize = 12,
            fontColor = { 180, 170, 160, 220 },
            textAlign = "center",
        },
    }

    if not result.failed then
        detailChildren[#detailChildren + 1] = UI.Label {
            text = string.format("基础分: %d + 平衡分: %d",
                result.baseScore, result.balanceScore),
            fontSize = 12,
            fontColor = { 180, 170, 160, 220 },
            textAlign = "center",
        }
        if result.halfPenalty then
            detailChildren[#detailChildren + 1] = UI.Label {
                text = "一方未到达圆心，分数减半!",
                fontSize = 12,
                fontColor = { 240, 180, 60, 255 },
                textAlign = "center",
            }
        end
    end

    detailChildren[#detailChildren + 1] = UI.Label {
        text = result.failed and "本局得分: 0"
            or string.format("本局得分: %d", result.score),
        fontSize = 14,
        fontColor = { 220, 200, 160, 255 },
        textAlign = "center",
    }
    detailChildren[#detailChildren + 1] = UI.Label {
        text = string.format("累计总分: %d", totalScore_),
        fontSize = 13,
        fontColor = { 160, 150, 140, 180 },
        textAlign = "center",
    }

    -- 主标题
    local titleText = result.failed and "阴阳失衡!" or
        (result.completionRate >= 1.0 and result.difference == 0 and "完美通关!" or "关卡完成")

    uiRoot_ = UI.Panel {
        id = "resultRoot",
        width = "100%",
        height = "100%",
        backgroundColor = GameConfig.Colors.BG,
        justifyContent = "center",
        alignItems = "center",
        children = {
            UI.Panel {
                width = "90%",
                maxWidth = 400,
                padding = 32,
                gap = 14,
                backgroundColor = { 30, 28, 38, 240 },
                borderRadius = 16,
                borderWidth = 1,
                borderColor = { 80, 70, 100, 100 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = string.format("第 %d 局结算", currentRound_),
                        fontSize = 14,
                        fontColor = { 160, 150, 140, 180 },
                    },
                    UI.Label {
                        text = titleText,
                        fontSize = 28,
                        fontColor = resultColor,
                    },
                    UI.Panel {
                        width = "100%",
                        padding = 12,
                        gap = 6,
                        backgroundColor = { 20, 18, 28, 200 },
                        borderRadius = 8,
                        children = detailChildren,
                    },
                    UI.Button {
                        text = btnText,
                        variant = "primary",
                        width = 200,
                        marginTop = 8,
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
            fontSize = 13,
            fontColor = { 180, 170, 160, 220 },
            textAlign = "center",
        }
    end

    uiRoot_ = UI.Panel {
        id = "summaryRoot",
        width = "100%",
        height = "100%",
        backgroundColor = GameConfig.Colors.BG,
        justifyContent = "center",
        alignItems = "center",
        children = {
            UI.Panel {
                width = "90%",
                maxWidth = 380,
                padding = 32,
                gap = 16,
                backgroundColor = { 30, 28, 38, 240 },
                borderRadius = 16,
                borderWidth = 1,
                borderColor = { 80, 70, 100, 100 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = "挑战完成!",
                        fontSize = 24,
                        fontColor = { 255, 220, 80, 255 },
                    },
                    UI.Panel {
                        width = "100%",
                        padding = 12,
                        gap = 6,
                        backgroundColor = { 20, 18, 28, 200 },
                        borderRadius = 8,
                        children = scoreChildren,
                    },
                    UI.Label {
                        text = string.format("总分: %d", totalScore_),
                        fontSize = 20,
                        fontColor = { 220, 200, 160, 255 },
                    },
                    UI.Button {
                        text = "返回主菜单",
                        variant = "primary",
                        width = 200,
                        marginTop = 8,
                        onClick = function(self)
                            ShowMainMenu()
                        end,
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

--- 执行移动
local function DoMove(direction)
    if currentScreen_ ~= SCREEN_PLAYING then return end
    if not controller_ or controller_.isComplete then return end

    local success = YinYangController.ExecuteMove(controller_, direction)
    if success then
        validMoves_ = YinYangController.GetValidMoves(controller_)

        -- 到达圆心导致的结束
        if controller_.isComplete then
            FinishLevel()
        end
    end
end

--- 结算当局
function FinishLevel()
    if not controller_ or not grid_ then return end

    local result = ScoreCalculator.Calculate(
        controller_.yinCount,
        controller_.yangCount,
        grid_.floorCount,
        controller_.turnCount,
        controller_.yinReachedCenter,
        controller_.yangReachedCenter
    )

    if not result.failed then
        totalScore_ = totalScore_ + result.score
    end
    roundScores_[#roundScores_ + 1] = result

    print(string.format(
        "=== 第 %d 局结束 | %s=%d %s=%d 差=%d | 覆盖%.0f%% | 回合%d | %s %d分 ===",
        currentRound_,
        GameConfig.Names.YANG, result.yangCount,
        GameConfig.Names.YIN, result.yinCount,
        result.difference,
        result.completionRate * 100,
        result.turnCount,
        result.failed and "失败" or "完成",
        result.score
    ))

    ShowResult(result)
end

-- ============================================================================
-- 事件处理
-- ============================================================================

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- 渲染器动画更新
    if mazeRenderer_ then
        MazeRendererMod.Update(mazeRenderer_, dt)
    end

    -- 切换闪烁衰减
    if switchFlashTimer_ > 0 then
        switchFlashTimer_ = switchFlashTimer_ - dt
    end

    -- 计时回合更新
    if currentScreen_ == SCREEN_PLAYING and controller_ and not controller_.isComplete then
        local event = YinYangController.UpdateTimer(controller_, dt)

        if event == "switch" or event == "skip_switch" then
            -- 回合切换
            validMoves_ = YinYangController.GetValidMoves(controller_)
            local name = YinYangController.GetForceName(controller_.activeForce)
            switchFlashText_ = name .. " 的回合"
            switchFlashTimer_ = 1.0
            print(string.format("切换到 %s (回合 %d)", name, controller_.turnCount))

        elseif event == "level_end" then
            FinishLevel()
        end
    end
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()

    if currentScreen_ == SCREEN_PLAYING then
        if key == KEY_W or key == KEY_UP then
            DoMove("up")
        elseif key == KEY_S or key == KEY_DOWN then
            DoMove("down")
        elseif key == KEY_A or key == KEY_LEFT then
            DoMove("left")
        elseif key == KEY_D or key == KEY_RIGHT then
            DoMove("right")
        elseif key == KEY_Z then
            if controller_ and not controller_.isComplete then
                if YinYangController.Undo(controller_) then
                    validMoves_ = YinYangController.GetValidMoves(controller_)
                end
            end
        elseif key == KEY_ESCAPE then
            ShowMainMenu()
        end
    elseif currentScreen_ == SCREEN_MENU then
        if key == KEY_RETURN or key == KEY_SPACE then
            StartNewRun()
        end
    end
end

---@param eventType string
---@param eventData MouseButtonDownEventData
function HandleMouseDown(eventType, eventData)
    if currentScreen_ ~= SCREEN_PLAYING then return end
    if not controller_ or controller_.isComplete then return end
    if not mazeRenderer_ or not grid_ then return end

    local button = eventData["Button"]:GetInt()
    if button ~= MOUSEB_LEFT then return end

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
        if direction then
            DoMove(direction)
        end
    end
end
