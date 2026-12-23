#pragma semicolon 1

#include <sourcemod>
#include <sdkhooks>
#include <sdktools>
#include <cstrike>
#include <eItems>
#include <smlib/arrays>
#include <smlib/math>
#include <dhooks>
#include <botmimic>
#include <PTaH>
#include <bot_steamids>

enum
{
	DEFIDX_DEAGLE = 1,
	DEFIDX_DUALIES = 2,
	DEFIDX_FIVESEVEN = 3,
	DEFIDX_GLOCK = 4,
	DEFIDX_AK47 = 7,
	DEFIDX_AUG = 8,
	DEFIDX_AWP = 9,
	DEFIDX_FAMAS = 10,
	DEFIDX_G3SG1 = 11,
	DEFIDX_GALIL = 13,
	DEFIDX_M249 = 14,
	DEFIDX_M4A4 = 16,
	DEFIDX_MAC10 = 17,
	DEFIDX_P90 = 19,
	DEFIDX_MP5SD = 23,
	DEFIDX_UMP45 = 24,
	DEFIDX_XM1014 = 25,
	DEFIDX_BIZON = 26,
	DEFIDX_MAG7 = 27,
	DEFIDX_NEGEV = 28,
	DEFIDX_SAWEDOFF = 29,
	DEFIDX_TEC9 = 30,
	DEFIDX_P2000 = 32,
	DEFIDX_MP7 = 33,
	DEFIDX_MP9 = 34,
	DEFIDX_NOVA = 35,
	DEFIDX_P250 = 36,
	DEFIDX_SCAR20 = 38,
	DEFIDX_SG556 = 39,
	DEFIDX_SSG08 = 40,
	DEFIDX_M4A1S = 60,
	DEFIDX_USPS = 61,
	DEFIDX_CZ75 = 63,
	DEFIDX_REVOLVER = 64,
	DEFIDX_FLASH = 43,
	DEFIDX_HE = 44,
	DEFIDX_SMOKE = 45,
	DEFIDX_MOLOTOV = 46,
	DEFIDX_DECOY = 47,
	DEFIDX_INCENDIARY = 48
};

const float HalfHumanHeight = 36.0;

char g_szCrosshairCode[MAXPLAYERS+1][35], g_szPreviousBuy[MAXPLAYERS+1][128];
bool g_bIsBombScenario, g_bIsHostageScenario, g_bFreezetimeEnd, g_bBombPlanted, g_bHalftimeSwitch, g_bIsCompetitive;
bool g_bForceT, g_bForceCT;
bool g_bUseCZ75[MAXPLAYERS+1], g_bUseUSP[MAXPLAYERS+1], g_bUseM4A1S[MAXPLAYERS+1], g_bDropWeapon[MAXPLAYERS+1], g_bHasGottenDrop[MAXPLAYERS+1], g_bCheapDrop[MAXPLAYERS+1], g_bBuyingCheapDrop[MAXPLAYERS+1];
bool g_bIsProBot[MAXPLAYERS+1], g_bThrowGrenade[MAXPLAYERS+1], g_bUncrouch[MAXPLAYERS+1];
float g_fDontSwitchUntil[MAXPLAYERS+1];
Handle g_hDontForceThrowTimer[MAXPLAYERS+1];
float g_fNadeSolvedOrigin[MAXPLAYERS+1][3];
bool g_bRoundEndResetDone;
// 本回合购买去重：Timer_CheckPlayer 每秒跑一次，不加标记会对同一个 bot
// 每秒重复下发同一条 buy 命令（冻结 15s × 9 bot ≈ 每回合上千条无效购买）
bool g_bBoughtGear[MAXPLAYERS+1], g_bBoughtNade[MAXPLAYERS+1], g_bBoughtPistol[MAXPLAYERS+1];
// sm_mark 派兵后用于定期重申移动目标（SmartBotMoveTo 只下一次，bot 到点会停住）
Handle g_hSquadTimer[MAXPLAYERS+1];
float g_fSquadPos[MAXPLAYERS+1][3];
// 上一次向该 bot 下发 SmartBotMoveTo 的游戏时间；用于给 0.5 秒的 Timer_MoveToBomb 限流。
// 不限流时 10 个 bot 每秒会触发 20 次导航路径重算，是引擎侧内存/CPU 的主要放大器。
float g_fLastMoveIssue[MAXPLAYERS+1];
// 派兵去包点时的停滞检测：连续若干次距离没有明显缩短，就认定这个点走不到，
// 释放在 bot 自己的任务逻辑，避免无限原地打转。
float g_fSquadLastDist[MAXPLAYERS+1];
int   g_iSquadStall[MAXPLAYERS+1];
int g_iProfileRank[MAXPLAYERS+1], g_iPlayerColor[MAXPLAYERS+1], g_iTarget[MAXPLAYERS+1], g_iPrevTarget[MAXPLAYERS+1], g_iDoingSmokeNum[MAXPLAYERS+1], g_iActiveWeapon[MAXPLAYERS+1];
int g_iCurrentRound, g_iRoundsPlayed, g_iCTScore, g_iTScore;
int g_iProfileRankOffset, g_iPlayerColorOffset;
int g_iBotTargetSpotOffset, g_iBotNearbyEnemiesOffset, g_iFireWeaponOffset, g_iEnemyVisibleOffset, g_iBotProfileOffset, g_iBotSafeTimeOffset, g_iBotEnemyOffset, g_iBotLookAtSpotStateOffset, g_iBotMoraleOffset, g_iBotTaskOffset, g_iBotDispositionOffset;
float g_fBotOrigin[MAXPLAYERS+1][3], g_fTargetPos[MAXPLAYERS+1][3], g_fNadeTarget[MAXPLAYERS+1][3], g_fNadeSolveTarget[MAXPLAYERS+1][3];
float g_fOriginalNoisePos[MAXPLAYERS+1][3];
float g_fRoundStart, g_fFreezeTimeEnd;
float g_fLookAngleMaxAccel[MAXPLAYERS+1], g_fReactionTime[MAXPLAYERS+1], g_fAggression[MAXPLAYERS+1], g_fShootTimestamp[MAXPLAYERS+1], g_fThrowNadeTimestamp[MAXPLAYERS+1], g_fCrouchTimestamp[MAXPLAYERS+1];
float g_fBombPos[3];
bool g_bNadeResolved[MAXPLAYERS+1];
int g_iNadeSolveDefIndex[MAXPLAYERS+1];

// ===== 战术指挥（sm_mark）=====
float g_fSiteA[3], g_fSiteB[3];
bool  g_bSitesReady;
int   g_iMarkCount;
float g_fLastMark;
int   g_iSquadTarget[MAXPLAYERS+1];   // 0=未指派 1=A 2=B
ConVar g_cvGameMode;
ConVar g_cvGameType;
ConVar g_cvRecoilScale;
ConVar g_cvMaxRounds;
ConVar g_cvOTMaxRounds;
ConVar g_cvHalftime;
ConVar g_cvCanClinch;
ConVar g_cvFreezeTime;
ConVar g_cvGravity;
ConVar g_cvMolotovDetonateTime;
ConVar g_cvMolotovMaxSlope;

// ===== 高频开销开关（用于二分定位崩溃触发源；0 = 关闭该部分）=====
// bs_think    每帧 SDKHook_ThinkPost 回调，量级最高
// bs_timers   0.5~1 秒的重复 timer（买枪 / 找包 / 丢枪）
// bs_detours  6 个 DHook detour（bot 感知 / 瞄准 / 狙击判定）
// 修改后需 changelevel 或重载插件才生效（SDKHook / timer 在 OnMapStart 安装）。
ConVar g_cvEnableThink;
ConVar g_cvEnableTimers;
ConVar g_cvEnableDetours;

Handle g_hBotMoveTo;
Handle g_hLookupBone;
Handle g_hGetBonePosition;
Handle g_hBotIsVisible;
Handle g_hBotIsHiding;
Handle g_hBotEquipBestWeapon;
Handle g_hBotSetLookAt;
Handle g_hSetCrosshairCode;
Handle g_hSwitchWeaponCall;
Handle g_hIsLineBlockedBySmoke;
Handle g_hBotBendLineOfSight;
Handle g_hBotThrowGrenade;
Handle g_hAddMoney;
Handle g_hOnAudibleEvent;
Handle g_hTryToRetreat;
Address g_pTheBots;
int g_iPlayerResourceEntity = -1;
int g_iAliveCountT, g_iAliveCountCT;
int g_iAvgMoneyT, g_iAvgMoneyCT;
float g_fWeaponPickupCooldown[MAXPLAYERS+1];
float g_fNadeLineupCooldown[MAXPLAYERS+1];
float g_fNadeArrivedTimestamp[MAXPLAYERS+1];
// CPU 优化：算雷失败冷却 + 全服每 tick 算雷预算
float g_fNextNadeSolve[MAXPLAYERS+1];
int g_iLastNadeSolveTick = -1, g_iLastNadeSolveClient = -1, g_iNadeSolvesThisTick;
#define NADE_SOLVE_FAIL_COOLDOWN 2.0
// CPU 优化：骨骼索引缓存（按模型索引失效），避免每次瞄准都做字符串骨骼查找 SDKCall
#define BONE_CACHE_SIZE 12
int g_iBoneCache[MAXPLAYERS+1][BONE_CACHE_SIZE];
int g_iBoneCacheModel[MAXPLAYERS+1];
// CPU 优化（VPROF 实测）：同 tick 内 9 个 Bot 查询同一玩家头部坐标只触发 1 次 GetBonePosition/SetupBones
int g_iHeadPosTick[MAXPLAYERS+1];
float g_fCachedHeadPos[MAXPLAYERS+1][3];

// ===== AI 回合战术导演与对枪变招系统 =====
ConVar g_cvEnableTactics;
ConVar g_cvTacticsAnnounce;
ConVar g_cvNadeLineupChance;

enum TacticPoint
{
	TP_T_A_MAIN = 0,
	TP_T_A_SPLIT,
	TP_T_MID,
	TP_T_B_MAIN,
	TP_T_B_SPLIT,
	TP_CT_PUSH_A,
	TP_CT_PUSH_MID,
	TP_CT_PUSH_B,
	TP_CT_FLANK,
	TP_COUNT
}

enum TPlaybook
{
	TPLAY_NONE = 0,
	TPLAY_RUSH_A,
	TPLAY_RUSH_B,
	TPLAY_DEFAULT_A,
	TPLAY_DEFAULT_B,
	TPLAY_SPLIT_A,
	TPLAY_SPLIT_B,
	TPLAY_FAKE_A_TO_B,
	TPLAY_FAKE_B_TO_A,
	TPLAY_LURK_A,
	TPLAY_LURK_B
}

enum CTPlaybook
{
	CTPLAY_NONE = 0,
	CTPLAY_STANDARD,
	CTPLAY_PUSH_A,
	CTPLAY_PUSH_MID,
	CTPLAY_PUSH_B,
	CTPLAY_STACK_A,
	CTPLAY_STACK_B,
	CTPLAY_MID_CONTEST
}

enum BotRole
{
	ROLE_NONE = 0,
	ROLE_ENTRY,
	ROLE_SPLIT,
	ROLE_DEFAULT_HOLD,
	ROLE_FAKE_DECOY,
	ROLE_FAKE_WAIT,
	ROLE_LURKER,
	ROLE_CT_HOLD,
	ROLE_CT_PUSHER,
	ROLE_CT_STACK,
	ROLE_CT_MID,
	ROLE_CT_FLANKER
}

const int TACTIC_MAX_VARIANTS = 4;

float g_fTacticPts[view_as<int>(TP_COUNT)][3];
bool g_bHasTacticPt[view_as<int>(TP_COUNT)];
float g_fTacticVariants[view_as<int>(TP_COUNT)][TACTIC_MAX_VARIANTS][3];
int g_iTacticVariantCount[view_as<int>(TP_COUNT)];
bool g_bTacticsMapLoaded;
int g_iSiteAIdx = 0; // 0: g_fSiteA=A, g_fSiteB=B; 1: 反之（由 t_a_main 自动校验）

bool g_bHasProPriors;
int g_iTWeightsFull[10];
int g_iTWeightsLow[10];
int g_iCTWeightsFull[7];
int g_iCTWeightsLow[7];
float g_fProExecDelayMin = 14.0;
float g_fProExecDelayMax = 24.0;
char g_szProPriorSource[64];
int g_iLoadedVariantTotal;

TPlaybook g_eTPlaybook = TPLAY_NONE;
TPlaybook g_eLastTPlaybook = TPLAY_NONE;
CTPlaybook g_eCTPlaybook = CTPLAY_NONE;
CTPlaybook g_eLastCTPlaybook = CTPLAY_NONE;
float g_fTExecuteTime;
bool g_bTExecuteTriggered;
float g_fCTPushEndTime;
bool g_bFirstBloodFired;

BotRole g_eBotRole[MAXPLAYERS+1];
int g_iBotTacticStage[MAXPLAYERS+1]; // 0=未接管/已释放 1=阶段1 2=阶段2
bool g_bBotHasStage2[MAXPLAYERS+1];
float g_fBotStage1Goal[MAXPLAYERS+1][3];
float g_fBotStage2Goal[MAXPLAYERS+1][3];
RouteType g_eBotStage1Route[MAXPLAYERS+1];
RouteType g_eBotStage2Route[MAXPLAYERS+1];
float g_fTacticLastDist[MAXPLAYERS+1];
int g_iTacticStall[MAXPLAYERS+1];

int g_iCombatStyle[MAXPLAYERS+1]; // 0=蹲射 1=站姿急停点射 2=横移拉枪
float g_fStrafeEndTime[MAXPLAYERS+1];
int g_iStrafeDir[MAXPLAYERS+1];
float g_fLastRetreatHurt[MAXPLAYERS+1];
bool g_bCTFlankerAssigned;

enum struct NadeLineup
{
	float fPos[3];
	float fLook[3];
	int iDefIndex;
	char szReplay[128];
	float fTimestamp;
	int iTeam;
}

ArrayList g_aNades;

static const char g_szTopBotNames[][] =
{
    "sh1ro", "ZywOo", "ropz", "donk", "m0NESY"
};

static char g_szBoneNames[][] = {
	"neck_0",
	"spine_2",
	"spine_1",
	"pelvis",
	"arm_upper_L",
	"arm_upper_R",
	"leg_upper_L",
	"leg_upper_R"
};

enum RouteType
{
	DEFAULT_ROUTE = 0, 
	FASTEST_ROUTE, 
	SAFEST_ROUTE, 
	RETREAT_ROUTE
}

float g_fBotCurrentGoal[MAXPLAYERS+1][3];
float g_fBotNextRepathTime[MAXPLAYERS+1];
RouteType g_eBotCurrentRoute[MAXPLAYERS+1];

enum PriorityType
{
	PRIORITY_LOWEST = -1,
	PRIORITY_LOW, 
	PRIORITY_MEDIUM, 
	PRIORITY_HIGH, 
	PRIORITY_UNINTERRUPTABLE
}

enum LookAtSpotState
{
	NOT_LOOKING_AT_SPOT,			///< not currently looking at a point in space
	LOOK_TOWARDS_SPOT,				///< in the process of aiming at m_lookAtSpot
	LOOK_AT_SPOT,					///< looking at m_lookAtSpot
	NUM_LOOK_AT_SPOT_STATES
}

enum GrenadeTossState
{
	NOT_THROWING,				///< not yet throwing
	START_THROW,				///< lining up throw
	THROW_LINED_UP,				///< pause for a moment when on-line
	FINISH_THROW				///< throwing
}

enum TaskType
{
	SEEK_AND_DESTROY,
	PLANT_BOMB,
	FIND_TICKING_BOMB,
	DEFUSE_BOMB,
	GUARD_TICKING_BOMB,
	GUARD_BOMB_DEFUSER,
	GUARD_LOOSE_BOMB,
	GUARD_BOMB_ZONE,
	GUARD_INITIAL_ENCOUNTER,
	ESCAPE_FROM_BOMB,
	HOLD_POSITION,
	FOLLOW,
	VIP_ESCAPE,
	GUARD_VIP_ESCAPE_ZONE,
	COLLECT_HOSTAGES,
	RESCUE_HOSTAGES,
	GUARD_HOSTAGES,
	GUARD_HOSTAGE_RESCUE_ZONE,
	MOVE_TO_LAST_KNOWN_ENEMY_POSITION,
	MOVE_TO_SNIPER_SPOT,
	SNIPING,
	ESCAPE_FROM_FLAMES,
	NUM_TASKS
}

enum DispositionType
{
	ENGAGE_AND_INVESTIGATE,								///< engage enemies on sight and investigate enemy noises
	OPPORTUNITY_FIRE,									///< engage enemies on sight, but only look towards enemy noises, dont investigate
	SELF_DEFENSE,										///< only engage if fired on, or very close to enemy
	IGNORE_ENEMIES,										///< ignore all enemies - useful for ducking around corners, running away, etc
	NUM_DISPOSITIONS
}

enum GamePhase
{
	GAMEPHASE_WARMUP_ROUND,
	GAMEPHASE_PLAYING_STANDARD,	
	GAMEPHASE_PLAYING_FIRST_HALF,
	GAMEPHASE_PLAYING_SECOND_HALF,
	GAMEPHASE_HALFTIME,
	GAMEPHASE_MATCH_ENDED,    
	GAMEPHASE_MAX
}

public Plugin myinfo = 
{
	name = "BOT Improvement", 
	author = "manico", 
	description = "Improves bots and does other things.", 
	version = "1.4.3", 
	url = "http://steamcommunity.com/id/manico001"
};

public void OnPluginStart()
{
    g_cvGameMode = FindConVar("game_mode");
    g_cvGameType = FindConVar("game_type");
    g_cvRecoilScale = FindConVar("weapon_recoil_scale");
    g_cvMaxRounds = FindConVar("mp_maxrounds");
    g_cvOTMaxRounds = FindConVar("mp_overtime_maxrounds");
    g_cvHalftime = FindConVar("mp_halftime");
    g_cvCanClinch = FindConVar("mp_match_can_clinch");
    g_cvFreezeTime = FindConVar("mp_freezetime");
    g_cvGravity = FindConVar("sv_gravity");
    g_cvMolotovDetonateTime = FindConVar("molotov_throw_detonate_time");
    g_cvMolotovMaxSlope = FindConVar("weapon_molotov_maxdetonateslope");
    
    g_bIsCompetitive = (g_cvGameMode.IntValue == 1 && g_cvGameType.IntValue == 0);

    g_cvEnableThink = CreateConVar("bs_think", "0",
        "启用 SDKHook_ThinkPost 回调（内部已 2 秒限流；仅写 bot 等级徽章/队友颜色/准星代码，不影响 AI）", FCVAR_NOTIFY);
    g_cvEnableTimers = CreateConVar("bs_timers", "1",
        "启用 0.5~1 秒重复 timer：买枪/找包/下包后拉人（0=关闭）", FCVAR_NOTIFY);
    g_cvEnableDetours = CreateConVar("bs_detours", "1",
        "启用 DHook detour：bot 听觉/视线/瞄准点/命中部位/三角函数（0=关闭）", FCVAR_NOTIFY);
    g_cvEnableTactics = CreateConVar("bs_tactics", "1",
        "启用回合战术导演与对枪身法变招（0=退回原版随机行为）", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvTacticsAnnounce = CreateConVar("bs_tactics_announce", "1",
        "回合开始向真人玩家播报己方战术剧本（0=关闭）", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvNadeLineupChance = CreateConVar("bs_nade_lineup_chance", "65.0",
        "Bot 路过定点道具位时触发投掷的概率（0-100）", FCVAR_NOTIFY, true, 0.0, true, 100.0);
    
    HookEventEx("round_prestart", OnRoundPreStart);
    HookEventEx("round_start", OnRoundStart);
    HookEventEx("round_end", OnRoundEnd);
    HookEventEx("round_freeze_end", OnFreezetimeEnd);
    
    HookEventEx("player_spawn", OnPlayerSpawn);
    HookEventEx("player_death", OnPlayerDeath);
    HookEventEx("player_hurt", OnPlayerHurt);
    
    HookEventEx("weapon_zoom", OnWeaponZoom);
    HookEventEx("weapon_fire", OnWeaponFire);

    HookEventEx("bomb_planted", OnBombPlanted);
    HookEventEx("bomb_defused", OnBombDefused);
    HookEventEx("bomb_beginplant", OnBombBeginPlant);
    HookEventEx("player_jump", OnPlayerJump);
    
    LoadSDK();
    LoadDetours();
    
    RegConsoleCmd("team", Command_Team);
    RegConsoleCmd("sm_validate_bots", Command_ValidateBots);
    RegConsoleCmd("sm_mark", Command_Mark, "标记 A/B 方向，按次数派 1~4 个队友过去");
    RegConsoleCmd("sm_mark_status", Command_MarkStatus, "打印 sm_mark 诊断信息到服务器控制台");
    RegConsoleCmd("sm_mark_swap", Command_MarkSwap, "交换 A/B 包点标签（每张图最多执行一次）");
    RegConsoleCmd("sm_bs_status", Command_BSStatus, "打印 bot_stuff 高频开关状态（bs_think/bs_timers/bs_detours）");
    RegConsoleCmd("sm_tactics_status", Command_TacticsStatus, "打印当前回合战术剧本与各 Bot 角色分配（加 all 看双方）");

    PrintToServer("[bot_stuff] 已加载 build 20261223（CPU/VA 优化 + 回合战术导演 + 对枪变招）");

    // Late-Load 自愈：中途重载插件时恢复在场 Bot 的 Pro 属性与地图战术数据
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsValidClient(i))
        {
            OnClientPostAdminCheck(i);
            if (IsFakeClient(i) && IsPlayerAlive(i) && g_bIsProBot[i])
                ApplyBotProfile(i);
        }
    }
    if (GetClientCount(true) > 0)
        OnMapStart();
}

public Action Command_Team(int iClient, int iArgs)
{
    if (iArgs < 2)
    {
        PrintToServer("Usage: team <TeamName> <t|ct>");
        return Plugin_Handled;
    }

    char szTeam[32], szSide[8], szPath[PLATFORM_MAX_PATH];
    GetCmdArg(1, szTeam, sizeof(szTeam));
    GetCmdArg(2, szSide, sizeof(szSide));

    if (strcmp(szSide, "ct", false) != 0 && strcmp(szSide, "t", false) != 0)
    {
        PrintToServer("Invalid side: %s (use t or ct)", szSide);
        return Plugin_Handled;
    }

    BuildPath(Path_SM, szPath, sizeof(szPath), "configs/bot_rosters.txt");
    if (!FileExists(szPath))
    {
        PrintToServer("Configuration file not found: %s", szPath);
        return Plugin_Handled;
    }

    KeyValues hKv = new KeyValues("Teams");
    if (!hKv.ImportFromFile(szPath))
    {
        delete hKv;
        PrintToServer("Unable to parse configuration file: %s", szPath);
        return Plugin_Handled;
    }

    if (!hKv.JumpToKey(szTeam))
    {
        delete hKv;
        PrintToServer("Unknown team: %s", szTeam);
        return Plugin_Handled;
    }

    char szPlayers[256], szLogo[64];
    hKv.GetString("players", szPlayers, sizeof(szPlayers));
    hKv.GetString("logo", szLogo, sizeof(szLogo), "");
    delete hKv;

    ServerCommand("bot_kick %s all", szSide);

    char szPlayerNames[5][MAX_NAME_LENGTH];
    int iCount = ExplodeString(szPlayers, ",", szPlayerNames, sizeof(szPlayerNames), sizeof(szPlayerNames[]));

    for (int i = 0; i < iCount; i++)
    {
        TrimString(szPlayerNames[i]);
        if (szPlayerNames[i][0] != '\0')
        {
            ServerCommand("bot_add_%s %s", szSide, szPlayerNames[i]);
        }
    }

    if (szLogo[0] != '\0')
    {
        int iLogoSlot = strcmp(szSide, "ct", false) == 0 ? 1 : 2;
        ServerCommand("mp_teamlogo_%d %s", iLogoSlot, szLogo);
    }

    return Plugin_Handled;
}

public Action Command_ValidateBots(int iClient, int iArgs)
{
    char szPath[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, szPath, sizeof(szPath), "configs/bot_rosters.txt");
    if (!FileExists(szPath))
    {
        PrintToServer("[Validate] Configuration file not found: %s", szPath);
        return Plugin_Handled;
    }

    KeyValues hKv = new KeyValues("Teams");
    if (!hKv.ImportFromFile(szPath))
    {
        delete hKv;
        PrintToServer("[Validate] Unable to parse configuration file: %s", szPath);
        return Plugin_Handled;
    }

    if (!hKv.GotoFirstSubKey())
    {
        delete hKv;
        PrintToServer("[Validate] No teams found.");
        return Plugin_Handled;
    }

    int iMissing, iTotal;
    do
    {
        char szTeamName[64], szPlayers[256];
        hKv.GetSectionName(szTeamName, sizeof(szTeamName));
        hKv.GetString("players", szPlayers, sizeof(szPlayers));

        char szPlayerNames[5][MAX_NAME_LENGTH];
        int iCount = ExplodeString(szPlayers, ",", szPlayerNames, sizeof(szPlayerNames), sizeof(szPlayerNames[]));

        for (int i = 0; i < iCount; i++)
        {
            TrimString(szPlayerNames[i]);
            if (szPlayerNames[i][0] == '\0')
                continue;

            iTotal++;
            if (!IsNameInBotDatabase(szPlayerNames[i]))
            {
                PrintToServer("[Validate] MISSING: \"%s\" (team: %s) not found in bot_info.json", szPlayerNames[i], szTeamName);
                iMissing++;
            }
        }
    }
    while (hKv.GotoNextKey());

    delete hKv;
    PrintToServer("[Validate] Done. %d/%d players checked, %d missing from bot_info.json.", iTotal, iTotal, iMissing);
    return Plugin_Handled;
}

public void OnMapStart()
{
    g_iProfileRankOffset = FindSendPropInfo("CCSPlayerResource", "m_nPersonaDataPublicLevel");
    if (g_iProfileRankOffset == -1)
    {
        LogError("Failed to find m_nPersonaDataPublicLevel offset");
    }
    
    g_iPlayerColorOffset = FindSendPropInfo("CCSPlayerResource", "m_iCompTeammateColor");
    if (g_iPlayerColorOffset == -1)
    {
        LogError("Failed to find m_iCompTeammateColor offset");
    }

    char szMap[PLATFORM_MAX_PATH];
    GetCurrentMap(szMap, sizeof(szMap));
    GetMapDisplayName(szMap, szMap, sizeof(szMap));
    ParseMapNades(szMap);

    g_bIsBombScenario = (FindEntityByClassname(-1, "func_bomb_target") != -1);
    g_bIsHostageScenario = (FindEntityByClassname(-1, "func_hostage_rescue") != -1);

    DetectBombsites();
    LoadMapTactics(szMap);

    if (g_cvEnableTimers.BoolValue)
    {
        CreateTimer(1.0, Timer_CheckPlayer, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
        CreateTimer(0.5, Timer_MoveToBomb, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
        CreateTimer(1.5, Timer_TacticsUpdate, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
        PrintToServer("[bot_stuff] bs_timers=1 已安装 Timer_CheckPlayer / Timer_MoveToBomb / Timer_TacticsUpdate");
    }
    else
    {
        PrintToServer("[bot_stuff] bs_timers=0 跳过重复 timer");
    }

    g_iPlayerResourceEntity = GetPlayerResourceEntity();
    if (g_iPlayerResourceEntity != -1)
    {
        if (g_cvEnableThink.BoolValue)
        {
            SDKHook(g_iPlayerResourceEntity, SDKHook_ThinkPost, OnThinkPost);
            PrintToServer("[bot_stuff] bs_think=1 已安装 SDKHook_ThinkPost");
        }
        else
        {
            PrintToServer("[bot_stuff] bs_think=0 跳过每帧 ThinkPost hook");
        }
    }
    else
    {
        LogError("Failed to find player resource entity");
    }

    Array_Fill(g_iPlayerColor, MaxClients + 1, -1);
}

public Action Timer_CheckPlayer(Handle hTimer, any data)
{
	int iHalfRound = g_cvMaxRounds.IntValue / 2;

	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsValidClient(i) || !IsFakeClient(i) || !IsPlayerAlive(i))
			continue;

		if (IsItMyChance(2.0))
			FakeClientCommand(i, "+lookatweapon;-lookatweapon");

		if (g_bDropWeapon[i])
			continue;

		bool bInBuyZone = view_as<bool>(GetEntProp(i, Prop_Send, "m_bInBuyZone"));
		if (!bInBuyZone)
			continue;

		int iAccount = GetEntProp(i, Prop_Send, "m_iAccount");
		int iTeam = GetClientTeam(i);
		int iArmor = GetEntProp(i, Prop_Data, "m_ArmorValue");
		bool bHasDefuser = view_as<bool>(GetEntProp(i, Prop_Send, "m_bHasDefuser"));
		bool bHasHelmet = view_as<bool>(GetEntProp(i, Prop_Send, "m_bHasHelmet"));
		int iPrimary = GetPlayerWeaponSlot(i, CS_SLOT_PRIMARY);

		char szCurrentWeapon[64];
		GetClientWeapon(i, szCurrentWeapon, sizeof(szCurrentWeapon));
		bool bDefaultPistol = IsDefaultPistol(szCurrentWeapon);
		
		bool bHasPrimary = IsValidEntity(iPrimary);
		int iFriendsWithPrimary = GetFriendsWithPrimary(i);

		// 手枪局：概率购买每回合只掷一次骰子（原来是每秒掷一次，15 秒内会重复买十几遍）
		if (g_iCurrentRound == 0 || g_iCurrentRound == iHalfRound)
		{
			if (g_bBoughtPistol[i])
				continue;
			g_bBoughtPistol[i] = true;

			int iRand = Math_GetRandomInt(1, 100);
			
			if (iRand <= 2)
				FakeClientCommand(i, "buy %s", (iTeam == CS_TEAM_CT) ? "elite" : "vest");
			else if (iRand <= 32)
				FakeClientCommand(i, "buy %s", (iTeam == CS_TEAM_CT) ? "defuser" : "p250");
			else if (iRand <= 92)
				FakeClientCommand(i, "buy vest");
			
			continue;
		}

		if (bHasPrimary || (iFriendsWithPrimary >= 1 && !bDefaultPistol))
		{
			// 护甲/拆弹器：只在下发过命令后标记，钱不够时下一轮还能重试
			if (!g_bBoughtGear[i])
			{
				bool bSent = false;
				if (iArmor < 50 || !bHasHelmet)
				{
					FakeClientCommand(i, "buy vesthelm");
					bSent = true;
				}

				if (iTeam == CS_TEAM_CT && !bHasDefuser)
				{
					FakeClientCommand(i, "buy defuser");
					bSent = true;
				}

				if (bSent)
					g_bBoughtGear[i] = true;
			}

			float fFreezeWindow = g_cvFreezeTime.FloatValue - 2.0;
			if (fFreezeWindow < 0.0)
				fFreezeWindow = 0.0;

			// 投掷物：窗口内只买一次（原来每秒重买一遍，且 flashbang 一次买两颗）
			if (!g_bBoughtNade[i] && GetGameTime() - g_fRoundStart > fFreezeWindow && !g_bFreezetimeEnd)
			{
				g_bBoughtNade[i] = true;

				FakeClientCommand(i, "buy smokegrenade");
				FakeClientCommand(i, "buy flashbang");
				FakeClientCommand(i, "buy flashbang");
				
				switch (Math_GetRandomInt(1, 3))
				{
					case 1: FakeClientCommand(i, "buy hegrenade");
					case 2: FakeClientCommand(i, "buy molotov");
					case 3:
					{
						FakeClientCommand(i, "buy hegrenade");
						FakeClientCommand(i, "buy molotov");
					}
				}
			}
		}
		else if ((!IsTeamForcing(iTeam) && ((iTeam == CS_TEAM_T) ? g_iAvgMoneyT : g_iAvgMoneyCT) < 3000 && iAccount > 2000 && !bHasPrimary) || iFriendsWithPrimary >= 1)
		{
			BuyEcoPistolAndGear(i, bDefaultPistol, iTeam, bHasDefuser);
		}
	}

	return Plugin_Continue;
}

void BuyEcoPistolAndGear(int iClient, bool bDefaultPistol, int iTeam, bool bHasDefuser)
{
	if (bDefaultPistol)
	{
		switch (Math_GetRandomInt(1, 5))
		{
			case 1: FakeClientCommand(iClient, "buy p250");
			case 2: FakeClientCommand(iClient, "buy tec9");
			case 3: FakeClientCommand(iClient, "buy deagle");
		}
	}
	else
	{
		switch (Math_GetRandomInt(1, 20))
		{
			case 1: FakeClientCommand(iClient, "buy vest");
			case 10: FakeClientCommand(iClient, "buy %s", (iTeam == CS_TEAM_CT && !bHasDefuser) ? "defuser" : "vest");
		}
	}
}

public Action Timer_MoveToBomb(Handle hTimer, any data)
{
	if (g_bBombPlanted)
	{
		int iPlantedC4 = FindEntityByClassname(-1, "planted_c4");
		if (!IsValidEntity(iPlantedC4))
			return Plugin_Continue;

		float fC4Pos[3];
		GetEntPropVector(iPlantedC4, Prop_Send, "m_vecOrigin", fC4Pos);

		bool bLastManStanding = (g_iAliveCountT == 0 && g_iAliveCountCT == 1);

		// 下包后 CT 分路绕后回防：存活 >= 2 名 CT 时，挑最远 1 名空闲 CT 经绕后点用 SAFEST_ROUTE 夹击
		int iFlanker = -1;
		if (g_cvEnableTactics.BoolValue && !g_bCTFlankerAssigned && g_iAliveCountCT >= 2 && !bLastManStanding)
		{
			float fMaxDist = -1.0;
			for (int i = 1; i <= MaxClients; i++)
			{
				if (!IsValidClient(i) || !IsFakeClient(i) || !IsPlayerAlive(i) || GetClientTeam(i) != CS_TEAM_CT)
					continue;
				if (g_iSquadTarget[i] != 0 || IsDontSwitchActive(i) || GetEntData(i, g_iBotNearbyEnemiesOffset) != 0)
					continue;
				TaskType eTask = GetTask(i);
				if (eTask == DEFUSE_BOMB || eTask == ESCAPE_FROM_BOMB || eTask == ESCAPE_FROM_FLAMES)
					continue;

				float fD = GetVectorDistance(g_fBotOrigin[i], fC4Pos);
				if (fD > 1100.0 && fD > fMaxDist)
				{
					fMaxDist = fD;
					iFlanker = i;
				}
			}
			if (iFlanker != -1)
			{
				g_bCTFlankerAssigned = true;
				g_eBotRole[iFlanker] = ROLE_CT_FLANKER;
				if (g_bHasTacticPt[view_as<int>(TP_CT_FLANK)] && fMaxDist > 1400.0)
				{
					g_iBotTacticStage[iFlanker] = 1;
					g_bBotHasStage2[iFlanker] = true;
					Array_Copy(g_fTacticPts[view_as<int>(TP_CT_FLANK)], g_fBotStage1Goal[iFlanker], 3);
					Array_Copy(fC4Pos, g_fBotStage2Goal[iFlanker], 3);
					g_eBotStage1Route[iFlanker] = SAFEST_ROUTE;
					g_eBotStage2Route[iFlanker] = SAFEST_ROUTE;
					g_fTacticLastDist[iFlanker] = 0.0;
					g_iTacticStall[iFlanker] = 0;
				}
			}
		}

		for (int i = 1; i <= MaxClients; i++)
		{
			if (!IsValidClient(i) || !IsFakeClient(i) || !IsPlayerAlive(i) || GetClientTeam(i) != CS_TEAM_CT)
				continue;

			if (!bLastManStanding && (IsDontSwitchActive(i) || GetEntData(i, g_iBotNearbyEnemiesOffset) != 0))
				continue;

			// 绕后 CT 由阶段逻辑或 SAFEST_ROUTE 走远端，不被正面 FASTEST_ROUTE 强拉
			if (g_eBotRole[i] == ROLE_CT_FLANKER && !bLastManStanding)
			{
				if (g_iBotTacticStage[i] == 0)
					SmartBotMoveTo(i, fC4Pos, SAFEST_ROUTE, 1.5);
				continue;
			}

			float fDistanceToBomb = GetVectorDistance(g_fBotOrigin[i], fC4Pos);

			if (GetTask(i) == ESCAPE_FROM_BOMB || GetTask(i) == ESCAPE_FROM_FLAMES)
				continue;

			bool bShouldMoveToBomb = (bLastManStanding && fDistanceToBomb > 30.0) || fDistanceToBomb > 2000.0;

			if (bShouldMoveToBomb)
			{
				if (eItems_GetWeaponSlotByWeapon(g_iActiveWeapon[i]) != CS_SLOT_KNIFE)
					SwitchWeapon(i, GetPlayerWeaponSlot(i, CS_SLOT_KNIFE));
				SmartBotMoveTo(i, fC4Pos, FASTEST_ROUTE, 1.2);
			}
		}
	}
	else if (g_bIsBombScenario && g_bFreezetimeEnd)
	{
		int iLooseC4 = FindLooseBomb();
		if (!IsValidEntity(iLooseC4))
			return Plugin_Continue;

		float fC4Pos[3];
		GetEntPropVector(iLooseC4, Prop_Send, "m_vecOrigin", fC4Pos);

		for (int i = 1; i <= MaxClients; i++)
		{
			if (!IsValidClient(i) || !IsFakeClient(i) || !IsPlayerAlive(i) || GetClientTeam(i) != CS_TEAM_CT)
				continue;

			if (GetEntData(i, g_iBotNearbyEnemiesOffset) != 0)
				continue;

			TaskType eTask = GetTask(i);
			if (eTask == GUARD_LOOSE_BOMB || eTask == DEFUSE_BOMB || eTask == ESCAPE_FROM_BOMB || eTask == ESCAPE_FROM_FLAMES || eTask == GUARD_HOSTAGES || eTask == COLLECT_HOSTAGES || eTask == RESCUE_HOSTAGES)
				continue;

			float fDist = GetVectorDistance(g_fBotOrigin[i], fC4Pos);
			if (fDist < 500.0)
				SetTask(i, GUARD_LOOSE_BOMB);
			else
				SmartBotMoveTo(i, fC4Pos, FASTEST_ROUTE, 1.2);
		}
	}

	return Plugin_Continue;
}

public Action Timer_DropWeapons(Handle hTimer, any data)
{
    if (GetGameTime() - g_fRoundStart <= 3.0)
        return Plugin_Continue;

    if (g_bFreezetimeEnd)
        return Plugin_Stop;

    ArrayList aBotsT = new ArrayList(2);
    ArrayList aBotsCT = new ArrayList(2);

    for (int iClient = 1; iClient <= MaxClients; iClient++)
    {
        if (!IsValidClient(iClient) || !IsFakeClient(iClient) || !IsPlayerAlive(iClient) || g_bDropWeapon[iClient])
            continue;

        int iPrimaryWeapon = GetPlayerWeaponSlot(iClient, CS_SLOT_PRIMARY);
        if (!IsValidEntity(iPrimaryWeapon))
            continue;

        int iDefIndex = GetEntProp(iPrimaryWeapon, Prop_Send, "m_iItemDefinitionIndex");
        CSWeaponID eWeaponID = CS_ItemDefIndexToID(iDefIndex);
        if (eWeaponID == CSWeapon_NONE)
            continue;

        int iMoney = GetEntProp(iClient, Prop_Send, "m_iAccount");
        int iWeaponPrice = CS_GetWeaponPrice(iClient, eWeaponID);
        if (iMoney < iWeaponPrice)
            continue;

        GetEntityClassname(iPrimaryWeapon, g_szPreviousBuy[iClient], sizeof(g_szPreviousBuy[]));
        ReplaceString(g_szPreviousBuy[iClient], sizeof(g_szPreviousBuy[]), "weapon_", "");

        int iEntry[2];
        iEntry[0] = iClient;
        iEntry[1] = iMoney;

        int iTeam = GetClientTeam(iClient);
        if (iTeam == CS_TEAM_T)
            aBotsT.PushArray(iEntry);
        else if (iTeam == CS_TEAM_CT)
            aBotsCT.PushArray(iEntry);
    }

    SortADTArrayCustom(aBotsT, Sort_BotMoneyDesc);
    SortADTArrayCustom(aBotsCT, Sort_BotMoneyDesc);

    bool bNeedDropT, bNeedDropCT;
    AssignDrops(aBotsT, aBotsCT, bNeedDropT, bNeedDropCT);

    if (bNeedDropT)
        CollectCheapDroppers(aBotsT, CS_TEAM_T);

    if (bNeedDropCT)
        CollectCheapDroppers(aBotsCT, CS_TEAM_CT);

    if ((bNeedDropT && aBotsT.Length > 0) || (bNeedDropCT && aBotsCT.Length > 0))
        AssignDrops(aBotsT, aBotsCT, bNeedDropT, bNeedDropCT);

    delete aBotsT;
    delete aBotsCT;

    return Plugin_Continue;
}

void AssignDrops(ArrayList aBotsT, ArrayList aBotsCT, bool &bNeedDropT, bool &bNeedDropCT)
{
    bNeedDropT = false;
    bNeedDropCT = false;

    for (int iClient = 1; iClient <= MaxClients; iClient++)
    {
        if (!IsValidClient(iClient) || !IsPlayerAlive(iClient) || g_bHasGottenDrop[iClient])
            continue;

        if (!GetEntProp(iClient, Prop_Send, "m_bInBuyZone"))
            continue;

        int iPrimaryWeapon = GetPlayerWeaponSlot(iClient, CS_SLOT_PRIMARY);
        int iMoney = GetEntProp(iClient, Prop_Send, "m_iAccount");
        int iTeam = GetClientTeam(iClient);

        if (IsValidEntity(iPrimaryWeapon) || iMoney >= 3000)
            continue;

        ArrayList aTeamBots = (iTeam == CS_TEAM_T) ? aBotsT : aBotsCT;
        
        if (aTeamBots.Length == 0)
        {
            if (iTeam == CS_TEAM_T)
                bNeedDropT = true;
            else
                bNeedDropCT = true;

            continue;
        }

        int iEntry[2];
        aTeamBots.GetArray(0, iEntry, 2);
        int iDropBot = iEntry[0];
        aTeamBots.Erase(0);

        float fEyePos[3];
        GetClientEyePosition(iClient, fEyePos);
        BotSetLookAt(iDropBot, "Use entity", fEyePos, PRIORITY_HIGH, 3.0, false, 5.0, false);
        
        g_bDropWeapon[iDropBot] = true;
        g_bHasGottenDrop[iClient] = true;
    }
}

void CollectCheapDroppers(ArrayList aTeamBots, int iTeam)
{
    aTeamBots.Clear();

    CSWeaponID eRifle = (iTeam == CS_TEAM_T) ? CSWeapon_GALILAR : CSWeapon_FAMAS;
    CSWeaponID eSMG = (iTeam == CS_TEAM_T) ? CSWeapon_MAC10 : CSWeapon_MP9;

    for (int iClient = 1; iClient <= MaxClients; iClient++)
    {
        if (!IsValidClient(iClient) || !IsFakeClient(iClient) || !IsPlayerAlive(iClient) || g_bDropWeapon[iClient])
            continue;

        if (GetClientTeam(iClient) != iTeam)
            continue;

        int iPrimaryWeapon = GetPlayerWeaponSlot(iClient, CS_SLOT_PRIMARY);
        if (!IsValidEntity(iPrimaryWeapon))
            continue;

        int iMoney = GetEntProp(iClient, Prop_Send, "m_iAccount");

        if (iMoney >= CS_GetWeaponPrice(iClient, eRifle))
            strcopy(g_szPreviousBuy[iClient], sizeof(g_szPreviousBuy[]), (iTeam == CS_TEAM_T) ? "galilar" : "famas");
        else if (iMoney >= CS_GetWeaponPrice(iClient, eSMG))
            strcopy(g_szPreviousBuy[iClient], sizeof(g_szPreviousBuy[]), (iTeam == CS_TEAM_T) ? "mac10" : "mp9");
        else
            continue;

        g_bCheapDrop[iClient] = true;

        int iEntry[2];
        iEntry[0] = iClient;
        iEntry[1] = iMoney;
        aTeamBots.PushArray(iEntry);
    }

    SortADTArrayCustom(aTeamBots, Sort_BotMoneyDesc);
}

public void OnMapEnd()
{
	// 不在这里 SDKUnhook。SourceHook 的移除是"立即 free 钩子条目 + 只按指针相等清
	// CHookContext+0x10/+0x0C、但不同步 m_State"，在可能处于回调栈内的时机解钩会让
	// 在途调用读到已释放的节点。SDKHooks 扩展会在实体销毁时自动清理该实体的钩子表，
	// 这里只重置缓存的实体句柄与定时器句柄。
	g_iPlayerResourceEntity = -1;
	for (int i = 1; i <= MaxClients; i++)
		g_hDontForceThrowTimer[i] = null;
}

public void OnClientPostAdminCheck(int iClient)
{
    g_iProfileRank[iClient] = Math_GetRandomInt(1, 40);

    if (!IsFakeClient(iClient))
    {
        char szColor[64];
        GetClientInfo(iClient, "cl_color", szColor, sizeof(szColor));
        g_iPlayerColor[iClient] = StringToInt(szColor);
        return;
    }

    g_bIsProBot[iClient] = IsBotInDatabase(iClient);

    if (g_bIsProBot[iClient])
    {
        GetBotCrosshairCode(iClient, g_szCrosshairCode[iClient], sizeof(g_szCrosshairCode[]));

        char szBotName[MAX_NAME_LENGTH];
        GetClientName(iClient, szBotName, sizeof(szBotName));

        if (IsTopBot(szBotName))
        {
            g_fLookAngleMaxAccel[iClient] = 100000.0;
            g_fReactionTime[iClient] = 0.0;
            g_fAggression[iClient] = 1.0;
        }
        else
        {
            g_fLookAngleMaxAccel[iClient] = Math_GetRandomFloat(4000.0, 7000.0);
            g_fReactionTime[iClient] = Math_GetRandomFloat(0.165, 0.325);
            g_fAggression[iClient] = Math_GetRandomFloat(0.0, 1.0);
        }
    }

    g_bUseUSP[iClient] = IsItMyChance(75.0);
    g_bUseM4A1S[iClient] = IsItMyChance(50.0);
    g_bUseCZ75[iClient] = IsItMyChance(20.0);
    g_fBotCurrentGoal[iClient][0] = 0.0;
    g_fBotCurrentGoal[iClient][1] = 0.0;
    g_fBotCurrentGoal[iClient][2] = 0.0;
    g_fBotNextRepathTime[iClient] = 0.0;
    g_eBotCurrentRoute[iClient] = DEFAULT_ROUTE;
}

public void OnRoundPreStart(Event eEvent, const char[] szName, bool bDontBroadcast)
{
    g_iCurrentRound = GameRules_GetProp("m_totalRoundsPlayed");

    g_bForceT = false;
    g_bForceCT = false;

    int iOvertimePlaying = GameRules_GetProp("m_nOvertimePlaying");
    GamePhase eGamePhase = view_as<GamePhase>(GameRules_GetProp("m_gamePhase"));

    if (g_cvHalftime.BoolValue && eGamePhase == GAMEPHASE_PLAYING_FIRST_HALF)
    {
        int iRoundsBeforeHalftime = iOvertimePlaying ? g_cvMaxRounds.IntValue + ((2 * iOvertimePlaying - 1) * (g_cvOTMaxRounds.IntValue / 2)) : (g_cvMaxRounds.IntValue / 2);
        if (iRoundsBeforeHalftime > 0 && g_iRoundsPlayed == iRoundsBeforeHalftime - 1)
        {
            g_bHalftimeSwitch = true;
            g_bForceT = true;
            g_bForceCT = true;
        }
    }

    if (eGamePhase != GAMEPHASE_PLAYING_FIRST_HALF)
    {
        int iNumWinsToClinch = GetNumWinsToClinch();
        if (g_iCTScore == iNumWinsToClinch - 1)
            g_bForceT = true;
        if (g_iTScore == iNumWinsToClinch - 1)
            g_bForceCT = true;
    }

    if (g_cvMaxRounds.IntValue > 0)
    {
        int iLastRound = (g_cvMaxRounds.IntValue - 1) + (iOvertimePlaying * g_cvOTMaxRounds.IntValue);
        if (g_iCurrentRound == iLastRound)
        {
            g_bForceT = true;
            g_bForceCT = true;
        }
    }
}

public void OnRoundStart(Event eEvent, const char[] szName, bool bDontBroadcast)
{
	g_bFreezetimeEnd = false;
	g_bBombPlanted = false;
	g_bRoundEndResetDone = false;
	g_bFirstBloodFired = false;
	g_bCTFlankerAssigned = false;
	g_fRoundStart = GetGameTime();
	g_bHalftimeSwitch = false;

	// 新回合：清掉上一回合的派兵指派与重申定时器（标记只在当前回合有效）
	for (int i = 1; i <= MaxClients; i++)
	{
		g_iHeadPosTick[i] = -1;
		g_iSquadTarget[i] = 0;
		g_eBotRole[i] = ROLE_NONE;
		g_iBotTacticStage[i] = 0;
		g_bBotHasStage2[i] = false;
		g_fTacticLastDist[i] = 0.0;
		g_iTacticStall[i] = 0;
		g_fStrafeEndTime[i] = 0.0;
		g_fLastRetreatHurt[i] = 0.0;
		g_fDontSwitchUntil[i] = 0.0;
		if (g_hDontForceThrowTimer[i] != null)
		{
			KillTimer(g_hDontForceThrowTimer[i]);
			g_hDontForceThrowTimer[i] = null;
		}
		if (g_hSquadTimer[i] != null)
		{
			KillTimer(g_hSquadTimer[i]);
			g_hSquadTimer[i] = null;
		}
	}

	bool bIsScenario = g_bIsBombScenario || g_bIsHostageScenario;
	int iTeam = g_bIsBombScenario ? CS_TEAM_CT : CS_TEAM_T;
	int iOppositeTeam = g_bIsBombScenario ? CS_TEAM_T : CS_TEAM_CT;

	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsValidClient(i) || !IsFakeClient(i) || !IsPlayerAlive(i))
			continue;

		g_bUncrouch[i] = IsItMyChance(50.0);
		g_bDropWeapon[i] = false;
		g_bHasGottenDrop[i] = false;
		g_bCheapDrop[i] = false;
		g_bThrowGrenade[i] = false;
		g_bNadeResolved[i] = false;

		g_bBoughtGear[i] = false;
		g_bBoughtNade[i] = false;
		g_bBoughtPistol[i] = false;

		g_iTarget[i] = -1;
		g_iPrevTarget[i] = -1;
		g_iDoingSmokeNum[i] = -1;
		g_fNadeArrivedTimestamp[i] = 0.0;

		g_fShootTimestamp[i] = 0.0;
		g_fThrowNadeTimestamp[i] = 0.0;
		g_fCrouchTimestamp[i] = 0.0;

		// 每回合随机分配交火身法风格：0=蹲射(45%) 1=站姿急停点射(30%) 2=横移拉枪(25%)
		int iStyleRoll = Math_GetRandomInt(1, 100);
		if (iStyleRoll <= 45)
			g_iCombatStyle[i] = 0;
		else if (iStyleRoll <= 75)
			g_iCombatStyle[i] = 1;
		else
			g_iCombatStyle[i] = 2;

		if (bIsScenario && !g_cvEnableTactics.BoolValue)
		{
			int iClientTeam = GetClientTeam(i);

			if (iClientTeam == iTeam)
				SetEntData(i, g_iBotMoraleOffset, -3);
			else if (g_bHalftimeSwitch && iClientTeam == iOppositeTeam)
				SetEntData(i, g_iBotMoraleOffset, 1);
		}
	}

	g_iAvgMoneyT = GetTeamAverageMoney(CS_TEAM_T);
	g_iAvgMoneyCT = GetTeamAverageMoney(CS_TEAM_CT);

	if (g_cvEnableTactics.BoolValue && g_bIsBombScenario)
		PlanRoundTactics();

	if (g_bIsCompetitive && g_cvEnableTimers.BoolValue)
		CreateTimer(0.5, Timer_DropWeapons, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

public void OnRoundEnd(Event eEvent, const char[] szName, bool bDontBroadcast)
{
    int iEnt = -1;
    
    while ((iEnt = FindEntityByClassname(iEnt, "cs_team_manager")) != -1)
    {
        int iTeamNum = GetEntProp(iEnt, Prop_Send, "m_iTeamNum");
        int iScore = GetEntProp(iEnt, Prop_Send, "m_scoreTotal");

        if (iTeamNum == CS_TEAM_CT)
            g_iCTScore = iScore;
        else if (iTeamNum == CS_TEAM_T)
            g_iTScore = iScore;
    }
    
    g_iRoundsPlayed = GameRules_GetProp("m_totalRoundsPlayed");
}

public void OnFreezetimeEnd(Event eEvent, const char[] szName, bool bDontBroadcast)
{
	g_bFreezetimeEnd = true;
	g_fFreezeTimeEnd = GetGameTime();
	UpdateAliveTeamCounts();

	// 错开本回合首次定点道具检索：避免全部 bot 在 freeze 结束后的同一 tick 集中执行 GetNearestGrenade
	float fNow = GetGameTime();
	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsValidClient(i) || !IsFakeClient(i) || !IsPlayerAlive(i))
			continue;

		g_fNadeLineupCooldown[i] = fNow + (i * 0.05);
	}
}

public void OnBombPlanted(Event eEvent, const char[] szName, bool bDontBroadcast)
{
	g_bBombPlanted = true;

	int iPlantedC4 = FindEntityByClassname(-1, "planted_c4");
	if (IsValidEntity(iPlantedC4))
		GetEntPropVector(iPlantedC4, Prop_Send, "m_vecOrigin", g_fBombPos);
}

public void OnBombDefused(Event eEvent, const char[] szName, bool bDontBroadcast)
{
	g_bBombPlanted = false;
}

public void OnPlayerJump(Event eEvent, const char[] szName, bool bDontBroadcast)
{
	int iClient = GetClientOfUserId(eEvent.GetInt("userid"));
	if (!IsValidClient(iClient) || !IsPlayerAlive(iClient))
		return;

	for (int i = 1; i <= MaxClients; i++)
	{
		if (i == iClient || !IsValidClient(i) || !IsPlayerAlive(i) || !IsFakeClient(i) || GetClientTeam(i) == GetClientTeam(iClient))
			continue;

		BotOnAudibleEvent(i, eEvent, iClient, 1100.0, PRIORITY_LOW, false);
	}
}

public void OnBombBeginPlant(Event eEvent, const char[] szName, bool bDontBroadcast)
{
	int iPlanter = GetClientOfUserId(eEvent.GetInt("userid"));
	if (!IsValidClient(iPlanter) || !IsPlayerAlive(iPlanter))
		return;

	float fPlanterPos[3];
	GetClientAbsOrigin(iPlanter, fPlanterPos);

	for (int i = 1; i <= MaxClients; i++)
	{
		if (i == iPlanter || !IsValidClient(i) || !IsPlayerAlive(i) || !IsFakeClient(i) || GetClientTeam(i) == GetClientTeam(iPlanter))
			continue;

		BotOnAudibleEvent(i, eEvent, iPlanter, 1100.0, PRIORITY_HIGH, true, false, fPlanterPos);

		if (!g_bIsProBot[i] || !CanThrowNade(i) || g_bThrowGrenade[i])
			continue;

		if (GetTask(i) == ESCAPE_FROM_BOMB || GetTask(i) == ESCAPE_FROM_FLAMES || GetEntityMoveType(i) == MOVETYPE_LADDER)
			continue;

		float fEyePos[3];
		GetClientEyePosition(i, fEyePos);

		if (GetVectorDistance(fPlanterPos, fEyePos) > 1500.0)
			continue;

		if (IsPointVisible(fEyePos, fPlanterPos))
			continue;

		if (!IsItMyChance(30.0))
			continue;

		int iNades[] = {DEFIDX_MOLOTOV, DEFIDX_INCENDIARY, DEFIDX_HE};
		int iNade = FindNadeByDefIndex(i, iNades, sizeof(iNades));
		if (iNade != -1)
			ProcessGrenadeThrow(i, fPlanterPos, iNade);
	}
}

public void OnPlayerDeath(Event eEvent, const char[] szName, bool bDontBroadcast)
{
	UpdateAliveTeamCounts();

	if (!g_cvEnableTactics.BoolValue || !g_bFreezetimeEnd || g_bBombPlanted)
		return;

	int iVictim = GetClientOfUserId(eEvent.GetInt("userid"));
	if (!IsValidClient(iVictim))
		return;

	// 释放死亡 Bot 的战术状态
	g_iBotTacticStage[iVictim] = 0;

	// 首杀联动提速：若 T 在控图/假打阶段拿到 CT 首杀（开局 >8s），提前转入执行进点
	if (!g_bFirstBloodFired)
	{
		g_bFirstBloodFired = true;
		if (GetClientTeam(iVictim) == CS_TEAM_CT && !g_bTExecuteTriggered && (GetGameTime() - g_fFreezeTimeEnd) > 8.0)
			g_bTExecuteTriggered = true;
	}
}

public void OnPlayerHurt(Event eEvent, const char[] szName, bool bDontBroadcast)
{
	if (!g_cvEnableTactics.BoolValue || !g_bFreezetimeEnd)
		return;

	int iVictim = GetClientOfUserId(eEvent.GetInt("userid"));
	int iAttacker = GetClientOfUserId(eEvent.GetInt("attacker"));
	if (!IsValidClient(iVictim) || !IsFakeClient(iVictim) || !IsPlayerAlive(iVictim) || !g_bIsProBot[iVictim])
		return;
	if (!IsValidClient(iAttacker) || GetClientTeam(iAttacker) == GetClientTeam(iVictim))
		return;

	int iHealth = eEvent.GetInt("health");
	if (iHealth <= 0 || iHealth > 65)
		return;

	TaskType eTask = GetTask(iVictim);
	if (eTask == PLANT_BOMB || eTask == DEFUSE_BOMB || eTask == ESCAPE_FROM_BOMB || eTask == ESCAPE_FROM_FLAMES)
		return;

	if (g_eTPlaybook == TPLAY_RUSH_A || g_eTPlaybook == TPLAY_RUSH_B)
	{
		if (GetClientTeam(iVictim) == CS_TEAM_T)
			return;
	}

	float fNow = GetGameTime();
	if (fNow - g_fLastRetreatHurt[iVictim] < 6.0)
		return;

	if (IsItMyChance(35.0))
	{
		g_fLastRetreatHurt[iVictim] = fNow;
		BotTryToRetreat(iVictim, 350.0, 1.4);
	}
}

void UpdateAliveTeamCounts()
{
	g_iAliveCountT = 0;
	g_iAliveCountCT = 0;

	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsValidClient(i) || !IsPlayerAlive(i))
			continue;

		int iTeam = GetClientTeam(i);
		if (iTeam == CS_TEAM_T)
			g_iAliveCountT++;
		else if (iTeam == CS_TEAM_CT)
			g_iAliveCountCT++;
	}
}

public void OnWeaponZoom(Event eEvent, const char[] szName, bool bDontBroadcast)
{
	int iClient = GetClientOfUserId(eEvent.GetInt("userid"));
	
	if (!IsValidClient(iClient) || !IsPlayerAlive(iClient) || !IsFakeClient(iClient))
		return;
	
	g_fShootTimestamp[iClient] = GetGameTime();
}

public void OnWeaponFire(Event eEvent, const char[] szName, bool bDontBroadcast)
{
	int iClient = GetClientOfUserId(eEvent.GetInt("userid"));
	if (!IsValidClient(iClient) || !IsPlayerAlive(iClient) || !IsFakeClient(iClient))
		return;

	char szWeaponName[32];
	eEvent.GetString("weapon", szWeaponName, sizeof(szWeaponName));

	if (IsValidClient(g_iTarget[iClient]) && StrEqual(szWeaponName, "weapon_deagle"))
	{
		float fTargetLoc[3];
		GetClientAbsOrigin(g_iTarget[iClient], fTargetLoc);
		
		float fRangeToEnemy = GetVectorDistance(g_fBotOrigin[iClient], fTargetLoc);
		if (fRangeToEnemy > 100.0)
			SetEntDataFloat(iClient, g_iFireWeaponOffset, GetEntDataFloat(iClient, g_iFireWeaponOffset) + Math_GetRandomFloat(0.20, 0.40));
	}

	if ((StrEqual(szWeaponName, "weapon_awp") || StrEqual(szWeaponName, "weapon_ssg08")) && IsItMyChance(50.0))
		RequestFrame(BeginQuickSwitch, GetClientUserId(iClient));

	if (StrEqual(szWeaponName, "weapon_awp") || StrEqual(szWeaponName, "weapon_ssg08"))
		RequestFrame(CheckSniperRetreat, GetClientUserId(iClient));
}

public void OnThinkPost(int iEnt)
{
	static float fLastThinkUpdate = 0.0;
	float fNow = GetGameTime();
	if (fNow - fLastThinkUpdate < 2.0)
		return;
	fLastThinkUpdate = fNow;

	// 安全性: SetEntDataArray 不做边界检查, 固定写 65 个 int 会覆盖实体之后的字段
	int iRankCount = GetEntPropArraySize(iEnt, Prop_Send, "m_nPersonaDataPublicLevel");
	if (iRankCount > MAXPLAYERS + 1)
		iRankCount = MAXPLAYERS + 1;
	for (int i = 0; i < iRankCount; i++)
		SetEntProp(iEnt, Prop_Send, "m_nPersonaDataPublicLevel", g_iProfileRank[i], _, i);

	int iColorCount = GetEntPropArraySize(iEnt, Prop_Send, "m_iCompTeammateColor");
	if (iColorCount > MAXPLAYERS + 1)
		iColorCount = MAXPLAYERS + 1;
	for (int i = 0; i < iColorCount; i++)
		SetEntProp(iEnt, Prop_Send, "m_iCompTeammateColor", g_iPlayerColor[i], _, i);

	Address pEntAddr = GetEntityAddress(iEnt);
	for (int i = 1; i <= MaxClients; i++)
		if (IsValidClient(i) && IsFakeClient(i))
			SetCrosshairCode(pEntAddr, i, g_szCrosshairCode[i]);
}

public Action CS_OnBuyCommand(int iClient, const char[] szWeapon)
{
	if (!IsValidClient(iClient) || !IsPlayerAlive(iClient) || !IsFakeClient(iClient))
		return Plugin_Continue;

	int iTeam = GetClientTeam(iClient);
	int iAccount = GetEntProp(iClient, Prop_Send, "m_iAccount");
	int iOwnAvgMoney = (iTeam == CS_TEAM_T) ? g_iAvgMoneyT : g_iAvgMoneyCT;
	bool bIsResetRound = IsResetRound();
	bool bIsEco = !bIsResetRound && !IsTeamForcing(iTeam) && iOwnAvgMoney < 3000;
	bool bIsFullSave = bIsEco && iAccount < 2000;

	if (strcmp(szWeapon, "vest") == 0 || strcmp(szWeapon, "vesthelm") == 0 || strcmp(szWeapon, "defuser") == 0)
		return bIsFullSave ? Plugin_Handled : Plugin_Continue;

	if (strcmp(szWeapon, "molotov") == 0 || strcmp(szWeapon, "incgrenade") == 0 || strcmp(szWeapon, "decoy") == 0 ||
	    strcmp(szWeapon, "flashbang") == 0 || strcmp(szWeapon, "hegrenade") == 0 || strcmp(szWeapon, "smokegrenade") == 0)
		return bIsEco ? Plugin_Handled : Plugin_Continue;

	if (strcmp(szWeapon, "p250") == 0 || strcmp(szWeapon, "tec9") == 0 || strcmp(szWeapon, "fiveseven") == 0 ||
	    strcmp(szWeapon, "deagle") == 0 || strcmp(szWeapon, "elite") == 0 || strcmp(szWeapon, "cz75a") == 0 ||
	    strcmp(szWeapon, "hkp2000") == 0 || strcmp(szWeapon, "usp_silencer") == 0 || strcmp(szWeapon, "glock") == 0 ||
	    strcmp(szWeapon, "revolver") == 0)
		return bIsFullSave ? Plugin_Handled : Plugin_Continue;

	if (bIsEco && !g_bBuyingCheapDrop[iClient])
		return Plugin_Handled;

	if (!g_bBuyingCheapDrop[iClient] && GetPlayerWeaponSlot(iClient, CS_SLOT_PRIMARY) != -1 &&
	    (strcmp(szWeapon, "galilar") == 0 || strcmp(szWeapon, "famas") == 0 || strcmp(szWeapon, "ak47") == 0 ||
	     strcmp(szWeapon, "m4a1") == 0 || strcmp(szWeapon, "ssg08") == 0 || strcmp(szWeapon, "aug") == 0 ||
	     strcmp(szWeapon, "sg556") == 0 || strcmp(szWeapon, "awp") == 0 || strcmp(szWeapon, "scar20") == 0 ||
	     strcmp(szWeapon, "g3sg1") == 0 || strcmp(szWeapon, "nova") == 0 || strcmp(szWeapon, "xm1014") == 0 ||
	     strcmp(szWeapon, "mag7") == 0 || strcmp(szWeapon, "m249") == 0 || strcmp(szWeapon, "negev") == 0 ||
	     strcmp(szWeapon, "mac10") == 0 || strcmp(szWeapon, "mp9") == 0 || strcmp(szWeapon, "mp7") == 0 ||
	     strcmp(szWeapon, "ump45") == 0 || strcmp(szWeapon, "p90") == 0 || strcmp(szWeapon, "bizon") == 0))
		return Plugin_Handled;

	int iEnemyAvgMoney = (iTeam == CS_TEAM_CT) ? g_iAvgMoneyT : g_iAvgMoneyCT;

	if ((strcmp(szWeapon, "ak47") == 0 || strcmp(szWeapon, "m4a1") == 0) && !g_bForceT && !g_bForceCT && !IsValidEntity(GetPlayerWeaponSlot(iClient, CS_SLOT_PRIMARY)) && IsItMyChance(40.0) && iEnemyAvgMoney < 2500)
	{
		if (iTeam == CS_TEAM_T && iAccount >= CS_GetWeaponPrice(iClient, CSWeapon_MAC10))
		{
			ReplaceWeapon(iClient, CS_SLOT_PRIMARY, "weapon_mac10", true);
			return Plugin_Changed;
		}
		else if (iTeam == CS_TEAM_CT && iAccount >= CS_GetWeaponPrice(iClient, CSWeapon_MP9))
		{
			ReplaceWeapon(iClient, CS_SLOT_PRIMARY, "weapon_mp9", true);
			return Plugin_Changed;
		}
	}

	if (strcmp(szWeapon, "m4a1") == 0)
	{
		if (g_bUseM4A1S[iClient] && iAccount >= CS_GetWeaponPrice(iClient, CSWeapon_M4A1_SILENCER))
		{
			ReplaceWeapon(iClient, CS_SLOT_PRIMARY, "weapon_m4a1_silencer", true);
			return Plugin_Changed;
		}

		if (IsItMyChance(5.0) && iAccount >= CS_GetWeaponPrice(iClient, CSWeapon_AUG))
		{
			ReplaceWeapon(iClient, CS_SLOT_PRIMARY, "weapon_aug", true);
			return Plugin_Changed;
		}
	}

	if (strcmp(szWeapon, "mac10") == 0 && IsItMyChance(40.0) && iAccount >= CS_GetWeaponPrice(iClient, CSWeapon_GALILAR))
	{
		ReplaceWeapon(iClient, CS_SLOT_PRIMARY, "weapon_galilar", true);
		return Plugin_Changed;
	}

	if (strcmp(szWeapon, "mp9") == 0)
	{
		if (IsItMyChance(40.0) && iAccount >= CS_GetWeaponPrice(iClient, CSWeapon_FAMAS))
		{
			ReplaceWeapon(iClient, CS_SLOT_PRIMARY, "weapon_famas", true);
			return Plugin_Changed;
		}

		if (IsItMyChance(15.0) && iAccount >= CS_GetWeaponPrice(iClient, CSWeapon_UMP45))
		{
			ReplaceWeapon(iClient, CS_SLOT_PRIMARY, "weapon_ump45", true);
			return Plugin_Changed;
		}
	}

	if ((strcmp(szWeapon, "tec9") == 0 || strcmp(szWeapon, "fiveseven") == 0) && g_bUseCZ75[iClient])
	{
		ReplaceWeapon(iClient, CS_SLOT_SECONDARY, "weapon_cz75a", true);
		return Plugin_Changed;
	}

	return Plugin_Continue;
}

public MRESReturn BotCOSandSIN(DHookReturn hReturn)
{
	hReturn.Value = 0;
	return MRES_Supercede;
}

public MRESReturn CCSBot_GetPartPosition(DHookReturn hReturn, DHookParam hParams)
{
	int iPart = hParams.Get(2);
	if (iPart != 2)
		return MRES_Ignored;

	int iPlayer = hParams.Get(1);
	float fHeadPos[3];
	if (!GetCachedHeadPos(iPlayer, fHeadPos))
		return MRES_Ignored;

	hReturn.SetVector(fHeadPos);
	return MRES_Override;
}

public MRESReturn CCSBot_OnAudibleEvent(int iBot, DHookParam hParams)
{
	if (hParams == null || hParams.IsNull(2))
		return MRES_Ignored;

	int iClient = hParams.Get(2);
	if (!IsValidClient(iClient) || GetClientTeam(iBot) == GetClientTeam(iClient))
		return MRES_Ignored;

	Address pActualOrigin = view_as<Address>(hParams.Get(7));
	if (pActualOrigin != Address_Null)
	{
		// Sound origin override (decoys, etc.)
		g_fOriginalNoisePos[iBot][0] = view_as<float>(LoadFromAddress(pActualOrigin, NumberType_Int32));
		g_fOriginalNoisePos[iBot][1] = view_as<float>(LoadFromAddress(pActualOrigin + view_as<Address>(4), NumberType_Int32));
		g_fOriginalNoisePos[iBot][2] = view_as<float>(LoadFromAddress(pActualOrigin + view_as<Address>(8), NumberType_Int32));
	}
	else
	{
		// Player's origin (ground level)
		GetClientAbsOrigin(iClient, g_fOriginalNoisePos[iBot]);
	}

	return MRES_Ignored;
}

public MRESReturn CCSBot_SetLookAt(int iClient, DHookParam hParams)
{
	char szDesc[64];
	DHookGetParamString(hParams, 1, szDesc, sizeof(szDesc));

	if (strcmp(szDesc, "Defuse bomb") == 0 || strcmp(szDesc, "Use entity") == 0 || strcmp(szDesc, "Open door") == 0 || strcmp(szDesc, "Hostage") == 0)
		return MRES_Ignored;
	else if (strcmp(szDesc, "Avoid Flashbang") == 0)
	{
		DHookSetParam(hParams, 3, PRIORITY_HIGH);
		return MRES_ChangedHandled;
	}
	else if (strcmp(szDesc, "Blind") == 0 || strcmp(szDesc, "Face outward") == 0)
		return MRES_Supercede;
	else if (strcmp(szDesc, "Breakable") == 0 || strcmp(szDesc, "Plant bomb on floor") == 0)
	{
		SetDontSwitch(iClient, 5.0);
		return MRES_Ignored;
	}
	else if (strcmp(szDesc, "Last Enemy Position") == 0)
	{
		if (IsValidClient(g_iTarget[iClient]) && IsPlayerAlive(g_iTarget[iClient]) && CanThrowNade(iClient) && IsItMyChance(1.0) && GetTask(iClient) != ESCAPE_FROM_BOMB && GetTask(iClient) != ESCAPE_FROM_FLAMES && GetEntityMoveType(iClient) != MOVETYPE_LADDER)
		{
			float fPos[3];
			DHookGetParamVector(hParams, 2, fPos);

			int iNades[] = {DEFIDX_HE, DEFIDX_MOLOTOV, DEFIDX_INCENDIARY, DEFIDX_FLASH, DEFIDX_SMOKE};
			int iNade = FindNadeByDefIndex(iClient, iNades, sizeof(iNades));
			if (iNade != -1 && ProcessGrenadeThrow(iClient, fPos, iNade))
				return MRES_Supercede;
		}

		return MRES_Ignored;
	}
	else if (strcmp(szDesc, "GrenadeThrowBend") == 0)
	{
		if (g_bThrowGrenade[iClient])
			hParams.SetVector(2, g_fNadeTarget[iClient]);

		hParams.Set(4, 8.0);
		hParams.Set(6, 1.5);
		return MRES_ChangedHandled;
	}
	else if (strcmp(szDesc, "Noise") == 0)
	{
		bool bIsWalking = !!GetEntProp(iClient, Prop_Send, "m_bIsWalking");
		float fClientEyes[3], fNoisePos[3];
		GetClientEyePosition(iClient, fClientEyes);
		DHookGetParamVector(hParams, 2, fNoisePos);

		if (IsItMyChance(15.0) && IsPointVisible(fClientEyes, fNoisePos) && LineGoesThroughSmoke(fClientEyes, fNoisePos) && !bIsWalking)
			DHookSetParam(hParams, 7, true);

		if (CanThrowNade(iClient) && IsItMyChance(3.0) && GetTask(iClient) != ESCAPE_FROM_BOMB && GetTask(iClient) != ESCAPE_FROM_FLAMES && GetEntityMoveType(iClient) != MOVETYPE_LADDER)
		{
			int iNades[] = {DEFIDX_HE, DEFIDX_MOLOTOV, DEFIDX_INCENDIARY, DEFIDX_FLASH};
			int iNade = FindNadeByDefIndex(iClient, iNades, sizeof(iNades));
			if (iNade != -1 && (ProcessGrenadeThrow(iClient, g_fOriginalNoisePos[iClient], iNade) || ProcessGrenadeThrow(iClient, fNoisePos, iNade)))
				return MRES_Supercede;
		}

		if (BotMimic_IsPlayerMimicing(iClient))
		{
			if (g_iDoingSmokeNum[iClient] != -1)
				SetNadeTimestamp(g_iDoingSmokeNum[iClient], GetGameTime());

			BotMimic_StopPlayerMimic(iClient);
		}

		if (eItems_GetWeaponSlotByWeapon(g_iActiveWeapon[iClient]) == CS_SLOT_KNIFE && GetTask(iClient) != ESCAPE_FROM_BOMB && GetTask(iClient) != ESCAPE_FROM_FLAMES)
			BotEquipBestWeapon(iClient, true);

		SetDontSwitch(iClient, 5.0);

		fNoisePos[2] += 25.0;
		DHookSetParamVector(hParams, 2, fNoisePos);
		return MRES_ChangedHandled;
	}
	else if (strcmp(szDesc, "Nearby enemy gunfire") == 0)
	{
		float fPos[3];
		DHookGetParamVector(hParams, 2, fPos);

		if (CanThrowNade(iClient) && IsItMyChance(25.0) && GetTask(iClient) != ESCAPE_FROM_BOMB && GetTask(iClient) != ESCAPE_FROM_FLAMES && GetEntityMoveType(iClient) != MOVETYPE_LADDER)
		{
			int iNades[] = {DEFIDX_HE, DEFIDX_MOLOTOV, DEFIDX_INCENDIARY, DEFIDX_FLASH, DEFIDX_SMOKE};
			int iNade = FindNadeByDefIndex(iClient, iNades, sizeof(iNades));
			if (iNade != -1 && (ProcessGrenadeThrow(iClient, g_fOriginalNoisePos[iClient], iNade) || ProcessGrenadeThrow(iClient, fPos, iNade)))
				return MRES_Supercede;
		}

		fPos[2] += 25.0;
		DHookSetParamVector(hParams, 2, fPos);
		return MRES_ChangedHandled;
	}
	else
	{
		float fPos[3];
		DHookGetParamVector(hParams, 2, fPos);
		fPos[2] += 25.0;
		DHookSetParamVector(hParams, 2, fPos);
		return MRES_ChangedHandled;
	}
}

public MRESReturn CCSBot_PickNewAimSpot(int iClient, DHookParam hParams)
{
    if (!g_bIsProBot[iClient])
        return MRES_Ignored;

    SelectBestTargetPos(iClient, g_fTargetPos[iClient]);

    if (!IsValidClient(g_iTarget[iClient]) || !IsPlayerAlive(g_iTarget[iClient]) || g_fTargetPos[iClient][2] == 0.0)
        return MRES_Ignored;

    SetEntDataVector(iClient, g_iBotTargetSpotOffset, g_fTargetPos[iClient]);
    return MRES_Ignored;
}

public Action OnPlayerRunCmd(int iClient, int &iButtons, int &iImpulse, float fVel[3], float fAngles[3], int &iWeapon, int &iSubtype, int &iCmdNum, int &iTickCount, int &iSeed, int iMouse[2])
{
	if (!IsValidClient(iClient) || !IsPlayerAlive(iClient) || !IsFakeClient(iClient))
		return Plugin_Continue;

	if (!g_bFreezetimeEnd && g_bDropWeapon[iClient] && view_as<LookAtSpotState>(GetEntData(iClient, g_iBotLookAtSpotStateOffset)) == LOOK_AT_SPOT)
	{
		if (g_bCheapDrop[iClient])
		{
			g_bBuyingCheapDrop[iClient] = true;
			FakeClientCommand(iClient, "buy %s", g_szPreviousBuy[iClient]);
			g_bBuyingCheapDrop[iClient] = false;
			RequestFrame(TossCheapDrop, GetClientUserId(iClient));
			g_bCheapDrop[iClient] = false;
		}
		else
		{
			CS_DropWeapon(iClient, GetPlayerWeaponSlot(iClient, CS_SLOT_PRIMARY), true);
			FakeClientCommand(iClient, "buy %s", g_szPreviousBuy[iClient]);
		}
		g_bDropWeapon[iClient] = false;
	}

	GetClientAbsOrigin(iClient, g_fBotOrigin[iClient]);
	g_iActiveWeapon[iClient] = GetEntPropEnt(iClient, Prop_Send, "m_hActiveWeapon");
	if (!IsValidEntity(g_iActiveWeapon[iClient]))
		return Plugin_Continue;

	if (!g_bFreezetimeEnd)
		return Plugin_Continue;

	float fNow = GetGameTime();
	int iDefIndex = GetEntProp(g_iActiveWeapon[iClient], Prop_Send, "m_iItemDefinitionIndex");

	float fPlayerVelocity[3];
	GetEntPropVector(iClient, Prop_Data, "m_vecAbsVelocity", fPlayerVelocity);
	fPlayerVelocity[2] = 0.0;
	float fSpeed = GetVectorLength(fPlayerVelocity);

	if ((g_iAliveCountT == 0 || g_iAliveCountCT == 0) && !IsDontSwitchActive(iClient))
	{
		if (eItems_GetWeaponSlotByDefIndex(iDefIndex) != CS_SLOT_KNIFE)
			SwitchWeapon(iClient, GetPlayerWeaponSlot(iClient, CS_SLOT_KNIFE));
		
		if (BotMimic_IsPlayerMimicing(iClient))
			BotMimic_StopPlayerMimic(iClient);
			
		if (!g_bRoundEndResetDone)
		{
			ResetNadeTimestamps();
			g_bRoundEndResetDone = true;
		}
		g_iDoingSmokeNum[iClient] = -1;
	}

	if (g_iDoingSmokeNum[iClient] == -1 && fNow >= g_fNadeLineupCooldown[iClient])
	{
		if (IsItMyChance(g_cvNadeLineupChance.FloatValue))
			g_iDoingSmokeNum[iClient] = GetNearestGrenade(iClient);
		g_fNadeLineupCooldown[iClient] = fNow + (g_iDoingSmokeNum[iClient] != -1 ? 1.0 : 1.5);
	}

	bool bIsStealthStage = g_cvEnableTactics.BoolValue
		&& g_iBotTacticStage[iClient] == 1
		&& (g_eBotRole[iClient] == ROLE_LURKER || g_eBotRole[iClient] == ROLE_FAKE_WAIT);

	if (!bIsStealthStage && GetDisposition(iClient) == SELF_DEFENSE)
		SetDisposition(iClient, ENGAGE_AND_INVESTIGATE);

	if (g_iDoingSmokeNum[iClient] != -1 && !BotMimic_IsPlayerMimicing(iClient))
	{
		NadeLineup sNade;
		g_aNades.GetArray(g_iDoingSmokeNum[iClient], sNade);
		float fDisToNade = GetVectorDistance(g_fBotOrigin[iClient], sNade.fPos);
		if (fDisToNade > 600.0 || GetEntData(iClient, g_iBotNearbyEnemiesOffset) > 0)
		{
			g_iDoingSmokeNum[iClient] = -1;
			BotEquipBestWeapon(iClient, true);
		}
		else
		{
			SetNadeTimestamp(g_iDoingSmokeNum[iClient], fNow);
			if (fDisToNade >= 25.0)
			{
				g_fNadeArrivedTimestamp[iClient] = 0.0;
				SmartBotMoveTo(iClient, sNade.fPos, FASTEST_ROUTE, 0.8);
			}
			else
			{
				// 已进入定点25码范围内：彻底停下步伐，绝不继续调用 SmartBotMoveTo 造成与 LookAt 视角冲突引发原地死循环打转！
				AutoStop(iClient, fVel, fAngles);
				BotSetLookAt(iClient, "Use entity", sNade.fLook, PRIORITY_HIGH, 2.0, false, 3.0, false);

				if (g_fNadeArrivedTimestamp[iClient] == 0.0)
					g_fNadeArrivedTimestamp[iClient] = fNow;

				// 速度降至10以下且在地面，或已对准目标角度，立即开始回放投掷
				if ((view_as<LookAtSpotState>(GetEntData(iClient, g_iBotLookAtSpotStateOffset)) == LOOK_AT_SPOT || fDisToNade < 15.0) && fSpeed < 10.0 && (GetEntityFlags(iClient) & FL_ONGROUND))
				{
					BotMimic_PlayRecordFromFile(iClient, sNade.szReplay);
					g_fNadeArrivedTimestamp[iClient] = 0.0;
				}
				// 超过2.5秒仍未成功触发回放（如录像缺失或被障碍卡住），主动超时放弃，切回主武器，杜绝原地罚站打转！
				else if (fNow - g_fNadeArrivedTimestamp[iClient] > 2.5)
				{
					g_iDoingSmokeNum[iClient] = -1;
					g_fNadeArrivedTimestamp[iClient] = 0.0;
					BotEquipBestWeapon(iClient, true);
				}
			}
		}
	}

	if (g_bThrowGrenade[iClient] && eItems_GetWeaponSlotByDefIndex(iDefIndex) == CS_SLOT_GRENADE)
	{
		// CPU 优化：已在 ProcessGrenadeThrow 算好，仅当 Bot 位移超过 24 码时才重算
		if (!g_bNadeResolved[iClient] && fSpeed < 5.0 && GetVectorDistance(g_fBotOrigin[iClient], g_fNadeSolvedOrigin[iClient], true) > 576.0)
		{
			float fLookAt[3];
			if (SolveGrenadeToss(iClient, g_fNadeSolveTarget[iClient], fLookAt, g_iNadeSolveDefIndex[iClient]))
				Array_Copy(fLookAt, g_fNadeTarget[iClient], 3);
		}
		g_bNadeResolved[iClient] = true;

		BotThrowGrenade(iClient, g_fNadeTarget[iClient]);
		g_fThrowNadeTimestamp[iClient] = fNow;
		g_bThrowGrenade[iClient] = false; // 关键修复：投掷指令只下发一次，切勿每帧(128Hz)狂轰滥炸重置导致Bot卡死捏雷！
	}

	bool bIsHiding = BotIsHiding(iClient);

	if (bIsStealthStage && (fNow - g_fFreezeTimeEnd) > 6.0 && !GetEntData(iClient, g_iEnemyVisibleOffset))
	{
		iButtons |= IN_SPEED;
	}

	if (IsSafe(iClient))
	{
		if (!bIsStealthStage)
		{
			iButtons &= ~IN_SPEED;
			// 严防在准备下包/正在下包/拆包期间被切刀强制打断！
			if (g_bIsProBot[iClient] && !IsDontSwitchActive(iClient) && eItems_GetWeaponSlotByDefIndex(iDefIndex) != CS_SLOT_KNIFE && !bIsHiding && GetTask(iClient) != PLANT_BOMB && GetTask(iClient) != DEFUSE_BOMB && iDefIndex != 49)
				SwitchWeapon(iClient, GetPlayerWeaponSlot(iClient, CS_SLOT_KNIFE));
		}
	}

	if (g_bIsProBot[iClient] && !g_bBombPlanted && GetTask(iClient) != COLLECT_HOSTAGES && GetTask(iClient) != RESCUE_HOSTAGES && GetTask(iClient) != GUARD_LOOSE_BOMB && GetTask(iClient) != PLANT_BOMB && GetTask(iClient) != ESCAPE_FROM_FLAMES)
	{
		if (fNow >= g_fWeaponPickupCooldown[iClient])
		{
			int iPrim = GetPlayerWeaponSlot(iClient, CS_SLOT_PRIMARY);
			if (!IsValidEntity(iPrim))
			{
				ProcessWeaponPickup(iClient);
			}
			g_fWeaponPickupCooldown[iClient] = fNow + 2.0;
		}
	}

	if (g_bIsProBot[iClient] && GetDisposition(iClient) != IGNORE_ENEMIES)
		ProcessCombat(iClient, iButtons, fVel, fAngles, iDefIndex, fSpeed, fNow, bIsHiding);

	if (g_bIsProBot[iClient] && CanThrowNade(iClient) && !g_bThrowGrenade[iClient] && !BotMimic_IsPlayerMimicing(iClient) && GetEntityMoveType(iClient) != MOVETYPE_LADDER && GetTask(iClient) != ESCAPE_FROM_BOMB && GetTask(iClient) != ESCAPE_FROM_FLAMES)
	{
		bool bIsEnemyVisible = !!GetEntData(iClient, g_iEnemyVisibleOffset);

		// CPU 优化：先掷概率再遍历玩家，避免每 tick 都跑 IsEnemyNearBomb 循环
		if (g_bBombPlanted && !bIsEnemyVisible && GetClientTeam(iClient) == CS_TEAM_T && IsItMyChance(0.5) && IsEnemyNearBomb())
		{
			float fClientEyes[3];
			GetClientEyePosition(iClient, fClientEyes);

			if (!IsPointVisible(fClientEyes, g_fBombPos))
			{
				int iDenialNades[] = {DEFIDX_MOLOTOV, DEFIDX_INCENDIARY, DEFIDX_HE};
				int iNade = FindNadeByDefIndex(iClient, iDenialNades, sizeof(iDenialNades));
				if (iNade != -1)
					ProcessGrenadeThrow(iClient, g_fBombPos, iNade);
			}
		}
	}

	return Plugin_Changed;
}

void ProcessWeaponPickup(int iClient)
{
	float fClientEyes[3];
	GetClientEyePosition(iClient, fClientEyes);

	int iSkipAK[2] = {DEFIDX_AK47, DEFIDX_AWP};
	TryPickupWeapon(iClient, "weapon_ak47", iSkipAK, sizeof(iSkipAK), CS_SLOT_PRIMARY, fClientEyes, g_fBotOrigin[iClient]);

	int iSkipM4[4] = {DEFIDX_AK47, DEFIDX_AWP, DEFIDX_M4A4, DEFIDX_M4A1S};
	TryPickupWeapon(iClient, "weapon_m4a1", iSkipM4, sizeof(iSkipM4), CS_SLOT_PRIMARY, fClientEyes, g_fBotOrigin[iClient]);

	int iSkipDeagle[1] = {DEFIDX_DEAGLE};
	TryPickupWeapon(iClient, "weapon_deagle", iSkipDeagle, sizeof(iSkipDeagle), CS_SLOT_SECONDARY, fClientEyes, g_fBotOrigin[iClient]);

	int iSkipTec9[5] = {DEFIDX_DEAGLE, DEFIDX_TEC9, DEFIDX_FIVESEVEN, DEFIDX_CZ75, DEFIDX_DUALIES};
	TryPickupWeapon(iClient, "weapon_tec9", iSkipTec9, sizeof(iSkipTec9), CS_SLOT_SECONDARY, fClientEyes, g_fBotOrigin[iClient]);
	TryPickupWeapon(iClient, "weapon_fiveseven", iSkipTec9, sizeof(iSkipTec9), CS_SLOT_SECONDARY, fClientEyes, g_fBotOrigin[iClient]);

	int iSkipP250[6] = {DEFIDX_DEAGLE, DEFIDX_TEC9, DEFIDX_FIVESEVEN, DEFIDX_CZ75, DEFIDX_P250, DEFIDX_DUALIES};
	TryPickupWeapon(iClient, "weapon_p250", iSkipP250, sizeof(iSkipP250), CS_SLOT_SECONDARY, fClientEyes, g_fBotOrigin[iClient]);

	int iSkipUSP[8] = {DEFIDX_DEAGLE, DEFIDX_TEC9, DEFIDX_FIVESEVEN, DEFIDX_CZ75, DEFIDX_P250, DEFIDX_P2000, DEFIDX_USPS, DEFIDX_DUALIES};
	TryPickupWeapon(iClient, "weapon_hkp2000", iSkipUSP, sizeof(iSkipUSP), CS_SLOT_SECONDARY, fClientEyes, g_fBotOrigin[iClient]);
}

void ProcessCombat(int iClient, int &iButtons, float fVel[3], float fAngles[3], int iDefIndex, float fSpeed, float fNow, bool bIsHiding)
{
	g_iTarget[iClient] = BotGetEnemy(iClient);

	float fTargetDistance;
	int iZoomLevel;
	bool bIsEnemyVisible = !!GetEntData(iClient, g_iEnemyVisibleOffset);
	bool bIsDucking = !!(GetEntityFlags(iClient) & FL_DUCKING);
	bool bIsReloading = IsPlayerReloading(iClient);
	bool bResumeZoom = !!GetEntProp(iClient, Prop_Send, "m_bResumeZoom");

	if (bResumeZoom)
		g_fShootTimestamp[iClient] = fNow;

	if (HasEntProp(g_iActiveWeapon[iClient], Prop_Send, "m_zoomLevel"))
		iZoomLevel = GetEntProp(g_iActiveWeapon[iClient], Prop_Send, "m_zoomLevel");

	if (bIsHiding && (iDefIndex == DEFIDX_AUG || iDefIndex == DEFIDX_SG556) && iZoomLevel == 0)
		iButtons |= IN_ATTACK2;
	else if (!bIsHiding && (iDefIndex == DEFIDX_AUG || iDefIndex == DEFIDX_SG556) && iZoomLevel == 1)
		iButtons |= IN_ATTACK2;

	if (bIsHiding && g_bUncrouch[iClient])
		iButtons &= ~IN_DUCK;

	if (!IsValidClient(g_iTarget[iClient]) || !IsPlayerAlive(g_iTarget[iClient]) || g_fTargetPos[iClient][2] == 0.0)
	{
		g_iPrevTarget[iClient] = g_iTarget[iClient];
		return;
	}

	if (BotMimic_IsPlayerMimicing(iClient))
	{
		if (g_iDoingSmokeNum[iClient] != -1)
			SetNadeTimestamp(g_iDoingSmokeNum[iClient], fNow);

		BotMimic_StopPlayerMimic(iClient);
	}

	if ((eItems_GetWeaponSlotByDefIndex(iDefIndex) == CS_SLOT_KNIFE || eItems_GetWeaponSlotByDefIndex(iDefIndex) == CS_SLOT_GRENADE) && GetTask(iClient) != ESCAPE_FROM_BOMB && GetTask(iClient) != ESCAPE_FROM_FLAMES)
		BotEquipBestWeapon(iClient, true);

	if (bIsEnemyVisible && GetEntityMoveType(iClient) != MOVETYPE_LADDER)
	{
		if (g_iPrevTarget[iClient] == -1)
		{
			g_fCrouchTimestamp[iClient] = fNow + Math_GetRandomFloat(0.23, 0.25);
			if (g_cvEnableTactics.BoolValue && g_iCombatStyle[iClient] == 2)
			{
				g_fStrafeEndTime[iClient] = fNow + Math_GetRandomFloat(0.18, 0.28);
				g_iStrafeDir[iClient] = (Math_GetRandomInt(0, 1) == 0) ? -1 : 1;
			}
		}
		fTargetDistance = GetVectorDistance(g_fBotOrigin[iClient], g_fTargetPos[iClient]);

		float fClientEyes[3], fClientAngles[3], fAimPunchAngle[3], fToAimSpot[3], fAimDir[3];
		GetClientEyePosition(iClient, fClientEyes);
		SubtractVectors(g_fTargetPos[iClient], fClientEyes, fToAimSpot);
		GetClientEyeAngles(iClient, fClientAngles);
		GetEntPropVector(iClient, Prop_Send, "m_aimPunchAngle", fAimPunchAngle);
		ScaleVector(fAimPunchAngle, g_cvRecoilScale.FloatValue);
		AddVectors(fClientAngles, fAimPunchAngle, fClientAngles);
		GetViewVector(fClientAngles, fAimDir);

		float fRangeToEnemy = NormalizeVector(fToAimSpot, fToAimSpot);
		float fOnTarget = GetVectorDotProduct(fToAimSpot, fAimDir);
		float fAimTolerance = Cosine(ArcTangent(32.0 / fRangeToEnemy));

		if (g_iPrevTarget[iClient] == -1 && fOnTarget > fAimTolerance)
			g_fCrouchTimestamp[iClient] = fNow + Math_GetRandomFloat(0.23, 0.25);

		if (IsRifleOrHeavy(iDefIndex) || IsSprayWeapon(iDefIndex))
		{
			bool bIsSpray = IsSprayWeapon(iDefIndex);
			bool bStrafePeek = (g_cvEnableTactics.BoolValue && g_iCombatStyle[iClient] == 2 && fNow < g_fStrafeEndTime[iClient] && fTargetDistance > 250.0 && fTargetDistance < 1800.0 && !bIsDucking);

			if (bStrafePeek)
			{
				fVel[0] = 0.0;
				fVel[1] = 250.0 * float(g_iStrafeDir[iClient]);
				iButtons &= ~IN_ATTACK;
			}
			else
			{
				if (fOnTarget > fAimTolerance && !bIsDucking && fTargetDistance < 2000.0 && !bIsSpray)
					AutoStop(iClient, fVel, fAngles);
				else if (fTargetDistance > 2000.0 && GetEntDataFloat(iClient, g_iFireWeaponOffset) == fNow)
					AutoStop(iClient, fVel, fAngles);
				if (fOnTarget > fAimTolerance && fTargetDistance < 2000.0)
				{
					iButtons &= ~IN_ATTACK;
					if (!bIsReloading && (fSpeed < 50.0 || bIsDucking || bIsSpray))
					{
						iButtons |= IN_ATTACK;
						SetEntDataFloat(iClient, g_iFireWeaponOffset, fNow);
					}
				}
			}
		}
		else if (iDefIndex == DEFIDX_DEAGLE)
		{
			if (fNow - GetEntDataFloat(iClient, g_iFireWeaponOffset) < 0.15 && !bIsDucking && !bIsReloading)
				AutoStop(iClient, fVel, fAngles);
		}
		else if (iDefIndex == DEFIDX_AWP || iDefIndex == DEFIDX_SSG08)
		{
			if (fTargetDistance < 2750.0 && !bIsReloading && GetEntProp(iClient, Prop_Send, "m_bIsScoped") && fNow - g_fShootTimestamp[iClient] > 0.4 && GetClientAimTarget(iClient, true) == g_iTarget[iClient])
			{
				iButtons |= IN_ATTACK;
				SetEntDataFloat(iClient, g_iFireWeaponOffset, fNow);
			}
		}

		// CPU 优化：已蹲下或风格为站姿点射时跳过射线检测，把 IsPointVisible 放到最后
		if (!bIsDucking && (!g_cvEnableTactics.BoolValue || g_iCombatStyle[iClient] == 0) && fNow >= g_fCrouchTimestamp[iClient] && IsRifleOrHeavy(iDefIndex) && fOnTarget > fAimTolerance && fTargetDistance < 2000.0 && !GetEntProp(g_iActiveWeapon[iClient], Prop_Data, "m_bInReload"))
		{
			float fClientLoc[3];
			Array_Copy(g_fBotOrigin[iClient], fClientLoc, 3);
			fClientLoc[2] += HalfHumanHeight;
			if (IsPointVisible(fClientLoc, g_fTargetPos[iClient]))
				iButtons |= IN_DUCK;
		}

		g_iPrevTarget[iClient] = g_iTarget[iClient];
	}
	else
	{
		g_iPrevTarget[iClient] = g_iTarget[iClient];
	}
}

public void OnPlayerSpawn(Event eEvent, const char[] szName, bool bDontBroadcast)
{
    int iClient = GetClientOfUserId(eEvent.GetInt("userid"));
    if (!IsValidClient(iClient))
        return;

    SetPlayerTeammateColor(iClient);

    if (!IsFakeClient(iClient))
        return;

    if (g_bIsProBot[iClient])
    {
        // 安全性: spawn 瞬间 CCSBot 的 profile 可能还没就绪, 失效时延迟重试而不是直接丢弃
        if (!ApplyBotProfile(iClient))
            CreateTimer(0.75, Timer_RetryBotProfile, GetClientUserId(iClient), TIMER_FLAG_NO_MAPCHANGE);
    }

    if (g_bUseUSP[iClient] && GetClientTeam(iClient) == CS_TEAM_CT)
    {
        char szWeapon[32];
        GetClientWeapon(iClient, szWeapon, sizeof(szWeapon));

        if (strcmp(szWeapon, "weapon_hkp2000") == 0)
            ReplaceWeapon(iClient, CS_SLOT_SECONDARY, "weapon_usp_silencer");
    }
}

// 把自定义 bot 参数写进 CCSBot 的 local profile; 指针无效时返回 false, 由调用方延迟重试
stock bool ApplyBotProfile(int iClient)
{
    if (g_iBotProfileOffset <= 0)
        return false;

    int iProfileAddr = GetEntData(iClient, g_iBotProfileOffset);
    if (iProfileAddr < 0x10000)
        return false;

    Address pLocalProfile = view_as<Address>(iProfileAddr);
    //All these offsets are inside BotProfileManager::Init which has strings for every botprofile parameter
    StoreToAddress(pLocalProfile + view_as<Address>(104), view_as<int>(g_fLookAngleMaxAccel[iClient]), NumberType_Int32);
    StoreToAddress(pLocalProfile + view_as<Address>(116), view_as<int>(g_fLookAngleMaxAccel[iClient]), NumberType_Int32);
    StoreToAddress(pLocalProfile + view_as<Address>(84), view_as<int>(g_fReactionTime[iClient]), NumberType_Int32);
    StoreToAddress(pLocalProfile + view_as<Address>(4), view_as<int>(g_fAggression[iClient]), NumberType_Int32);
    return true;
}

public Action Timer_RetryBotProfile(Handle hTimer, any iUserId)
{
    int iClient = GetClientOfUserId(iUserId);
    if (iClient < 1 || iClient > MaxClients || !IsClientInGame(iClient) || !IsFakeClient(iClient) || !g_bIsProBot[iClient])
        return Plugin_Stop;

    ApplyBotProfile(iClient);   // 只补一次, 还失败就放弃, 避免无限重试
    return Plugin_Stop;
}

public void BotMimic_OnPlayerStopsMimicing(int iClient, char[] szName, char[] szCategory, char[] szPath)
{
    g_iDoingSmokeNum[iClient] = -1;
    if (IsValidClient(iClient) && IsPlayerAlive(iClient))
    {
        BotEquipBestWeapon(iClient, true);
    }
}

public void OnClientDisconnect(int iClient)
{
	g_iProfileRank[iClient] = 0;
	g_iPlayerColor[iClient] = -1;
	g_bIsProBot[iClient] = false;
	g_bUseCZ75[iClient] = false;
	g_bUseUSP[iClient] = false;
	g_bUseM4A1S[iClient] = false;
	g_fDontSwitchUntil[iClient] = 0.0;
	if (g_hDontForceThrowTimer[iClient] != null)
	{
		KillTimer(g_hDontForceThrowTimer[iClient]);
		g_hDontForceThrowTimer[iClient] = null;
	}
	g_eBotRole[iClient] = ROLE_NONE;
	g_iBotTacticStage[iClient] = 0;
	g_bBotHasStage2[iClient] = false;
	g_fStrafeEndTime[iClient] = 0.0;
	g_fLastRetreatHurt[iClient] = 0.0;
	g_bDropWeapon[iClient] = false;
	g_bHasGottenDrop[iClient] = false;
	g_bCheapDrop[iClient] = false;
	g_bThrowGrenade[iClient] = false;
	g_bUncrouch[iClient] = false;
	g_iTarget[iClient] = -1;
	g_iPrevTarget[iClient] = -1;
	g_iDoingSmokeNum[iClient] = -1;
	g_fNadeArrivedTimestamp[iClient] = 0.0;
	g_fNextNadeSolve[iClient] = 0.0;
	g_iBoneCacheModel[iClient] = -1;
	g_iHeadPosTick[iClient] = -1;
	g_iActiveWeapon[iClient] = -1;
	g_fLookAngleMaxAccel[iClient] = 0.0;
	g_fReactionTime[iClient] = 0.0;
	g_fAggression[iClient] = 0.0;
	g_fShootTimestamp[iClient] = 0.0;
	g_fThrowNadeTimestamp[iClient] = 0.0;
	g_fCrouchTimestamp[iClient] = 0.0;
	g_fWeaponPickupCooldown[iClient] = 0.0;
	g_fNadeLineupCooldown[iClient] = 0.0;
	g_fBotCurrentGoal[iClient][0] = 0.0;
	g_fBotCurrentGoal[iClient][1] = 0.0;
	g_fBotCurrentGoal[iClient][2] = 0.0;
	g_fBotNextRepathTime[iClient] = 0.0;
	g_eBotCurrentRoute[iClient] = DEFAULT_ROUTE;
	g_szCrosshairCode[iClient][0] = '\0';
}

void ParseMapNades(const char[] szMap)
{
	delete g_aNades;
	g_aNades = new ArrayList(sizeof(NadeLineup));

	char szPath[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, szPath, sizeof(szPath), "configs/bot_nades.txt");
	
	if (!FileExists(szPath))
	{
		PrintToServer("Configuration file %s is not found.", szPath);
		return;
	}
	
	KeyValues hKv = new KeyValues("Nades");
	if (!hKv.ImportFromFile(szPath))
	{
		delete hKv;
		PrintToServer("Unable to parse Key Values file %s.", szPath);
		return;
	}
	
	if (!hKv.JumpToKey(szMap))
	{
		delete hKv;
		PrintToServer("No nades found for %s.", szMap);
		return;
	}
	
	if (!hKv.GotoFirstSubKey())
	{
		delete hKv;
		PrintToServer("Nades are not configured right for %s.", szMap);
		return;
	}
	
	do
	{
		NadeLineup sNade;
		char szTeam[4];

		hKv.GetVector("position", sNade.fPos);
		hKv.GetVector("lookat", sNade.fLook);
		sNade.iDefIndex = hKv.GetNum("nadedefindex");
		hKv.GetString("replay", sNade.szReplay, sizeof(sNade.szReplay));
		sNade.fTimestamp = hKv.GetFloat("timestamp");

		sNade.iTeam = CS_TEAM_NONE;
		hKv.GetString("team", szTeam, sizeof(szTeam));
		if (strcmp(szTeam, "CT", false) == 0)
			sNade.iTeam = CS_TEAM_CT;
		else if (strcmp(szTeam, "T", false) == 0)
			sNade.iTeam = CS_TEAM_T;

		g_aNades.PushArray(sNade);
	}
	while (hKv.GotoNextKey());
	
	delete hKv;
}

public void LoadSDK()
{
	GameData hConf = new GameData("botstuff.games");
	if (hConf == null)
		SetFailState("Failed to find botstuff.games game config.");

	g_pTheBots = SetupAddress(hConf, "TheBots");
	g_iBotTargetSpotOffset = SetupOffset(hConf, "CCSBot::m_targetSpot");
	g_iBotNearbyEnemiesOffset = SetupOffset(hConf, "CCSBot::m_nearbyEnemyCount");
	g_iFireWeaponOffset = SetupOffset(hConf, "CCSBot::m_fireWeaponTimestamp");
	g_iEnemyVisibleOffset = SetupOffset(hConf, "CCSBot::m_isEnemyVisible");
	g_iBotProfileOffset = SetupOffset(hConf, "CCSBot::m_pLocalProfile");
	g_iBotSafeTimeOffset = SetupOffset(hConf, "CCSBot::m_safeTime");
	g_iBotEnemyOffset = SetupOffset(hConf, "CCSBot::m_enemy");
	g_iBotLookAtSpotStateOffset = SetupOffset(hConf, "CCSBot::m_lookAtSpotState");
	g_iBotMoraleOffset = SetupOffset(hConf, "CCSBot::m_morale");
	g_iBotTaskOffset = SetupOffset(hConf, "CCSBot::m_task");
	g_iBotDispositionOffset = SetupOffset(hConf, "CCSBot::m_disposition");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CCSBot::MoveTo");
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_Pointer);
	PrepSDKCall_AddParameter(SDKType_PlainOldData, SDKPass_Plain);
	if ((g_hBotMoveTo = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CCSBot::MoveTo");

	StartPrepSDKCall(SDKCall_Entity);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CBaseAnimating::LookupBone");
	PrepSDKCall_AddParameter(SDKType_String, SDKPass_Pointer);
	PrepSDKCall_SetReturnInfo(SDKType_PlainOldData, SDKPass_Plain);
	if ((g_hLookupBone = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CBaseAnimating::LookupBone");

	StartPrepSDKCall(SDKCall_Entity);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CBaseAnimating::GetBonePosition");
	PrepSDKCall_AddParameter(SDKType_PlainOldData, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_ByRef, _, VENCODE_FLAG_COPYBACK);
	PrepSDKCall_AddParameter(SDKType_QAngle, SDKPass_ByRef, _, VENCODE_FLAG_COPYBACK);
	if ((g_hGetBonePosition = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CBaseAnimating::GetBonePosition");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CCSBot::IsVisible");
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_Pointer);
	PrepSDKCall_AddParameter(SDKType_Bool, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_CBaseEntity, SDKPass_Pointer, VDECODE_FLAG_ALLOWNULL);
	PrepSDKCall_SetReturnInfo(SDKType_Bool, SDKPass_Plain);
	if ((g_hBotIsVisible = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CCSBot::IsVisible");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CCSBot::IsAtHidingSpot");
	PrepSDKCall_SetReturnInfo(SDKType_Bool, SDKPass_Plain);
	if ((g_hBotIsHiding = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CCSBot::IsAtHidingSpot");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CCSBot::EquipBestWeapon");
	PrepSDKCall_AddParameter(SDKType_Bool, SDKPass_Plain);
	if ((g_hBotEquipBestWeapon = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CCSBot::EquipBestWeapon");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CCSBot::SetLookAt");
	PrepSDKCall_AddParameter(SDKType_String, SDKPass_Pointer);
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_PlainOldData, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Float, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Bool, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Float, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Bool, SDKPass_Plain);
	if ((g_hBotSetLookAt = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CCSBot::SetLookAt");

	StartPrepSDKCall(SDKCall_Raw);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "SetCrosshairCode");
	PrepSDKCall_AddParameter(SDKType_PlainOldData, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_String, SDKPass_Pointer);
	if ((g_hSetCrosshairCode = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: SetCrosshairCode");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Virtual, "Weapon_Switch");
	PrepSDKCall_AddParameter(SDKType_CBaseEntity, SDKPass_Pointer, VDECODE_FLAG_ALLOWNULL);
	PrepSDKCall_AddParameter(SDKType_PlainOldData, SDKPass_Plain);
	if ((g_hSwitchWeaponCall = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: Weapon_Switch");

	StartPrepSDKCall(SDKCall_Raw);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CBotManager::IsLineBlockedBySmoke");
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_Pointer);
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_Pointer);
	PrepSDKCall_SetReturnInfo(SDKType_Bool, SDKPass_Plain);
	if ((g_hIsLineBlockedBySmoke = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CBotManager::IsLineBlockedBySmoke");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CCSBot::BendLineOfSight");
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_ByRef, _, VENCODE_FLAG_COPYBACK);
	PrepSDKCall_AddParameter(SDKType_Float, SDKPass_Plain);
	PrepSDKCall_SetReturnInfo(SDKType_Bool, SDKPass_Plain);
	if ((g_hBotBendLineOfSight = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CCSBot::BendLineOfSight");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CCSBot::ThrowGrenade");
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_Pointer);
	if ((g_hBotThrowGrenade = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CCSBot::ThrowGrenade");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CCSPlayer::AddAccount");
	PrepSDKCall_AddParameter(SDKType_PlainOldData, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Bool, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Bool, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_String, SDKPass_Pointer);
	if ((g_hAddMoney = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CCSPlayer::AddAccount");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CCSBot::OnAudibleEvent");
	PrepSDKCall_AddParameter(SDKType_PlainOldData, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_CBasePlayer, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Float, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_PlainOldData, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Bool, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Bool, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_Pointer, VDECODE_FLAG_ALLOWNULL);
	if ((g_hOnAudibleEvent = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CCSBot::OnAudibleEvent");

	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetFromConf(hConf, SDKConf_Signature, "CCSBot::TryToRetreat");
	PrepSDKCall_AddParameter(SDKType_Float, SDKPass_Plain);
	PrepSDKCall_AddParameter(SDKType_Float, SDKPass_Plain);
	PrepSDKCall_SetReturnInfo(SDKType_Bool, SDKPass_Plain);
	if ((g_hTryToRetreat = EndPrepSDKCall()) == null)
		SetFailState("Failed to create SDKCall: CCSBot::TryToRetreat");

	delete hConf;
}

public void LoadDetours()
{
	if (!g_cvEnableDetours.BoolValue)
	{
		PrintToServer("[bot_stuff] bs_detours=0，跳过全部 DHook detour（bot 感知/瞄准退回原版）");
		return;
	}

	GameData hConf = new GameData("botstuff.games");
	if (hConf == null)
	{
		SetFailState("Failed to load botstuff.games gamedata.");
		return;
	}

	SetupDetour(hConf, "CCSBot::SetLookAt", Hook_Pre, CCSBot_SetLookAt);
	SetupDetour(hConf, "CCSBot::PickNewAimSpot", Hook_Post, CCSBot_PickNewAimSpot);
	SetupDetour(hConf, "BotCOS", Hook_Pre, BotCOSandSIN);
	SetupDetour(hConf, "BotSIN", Hook_Pre, BotCOSandSIN);
	SetupDetour(hConf, "CCSBot::GetPartPosition", Hook_Pre, CCSBot_GetPartPosition);
	SetupDetour(hConf, "CCSBot::OnAudibleEvent", Hook_Pre, CCSBot_OnAudibleEvent);

	delete hConf;

	PrintToServer("[bot_stuff] bs_detours=1，已安装 6 个 DHook detour");
}

public int LookupBone(int iEntity, const char[] szName)
{
	return SDKCall(g_hLookupBone, iEntity, szName);
}

// 骨骼索引只取决于模型，模型不变时直接复用缓存（-2 表示未查询）
int GetCachedBone(int iEntity, int iSlot, const char[] szName)
{
	if (iEntity < 1 || iEntity > MaxClients || iSlot < 0 || iSlot >= BONE_CACHE_SIZE)
		return LookupBone(iEntity, szName);

	int iModel = GetEntProp(iEntity, Prop_Send, "m_nModelIndex");
	if (iModel != g_iBoneCacheModel[iEntity])
	{
		g_iBoneCacheModel[iEntity] = iModel;
		for (int i = 0; i < BONE_CACHE_SIZE; i++)
			g_iBoneCache[iEntity][i] = -2;
	}

	if (g_iBoneCache[iEntity][iSlot] == -2)
		g_iBoneCache[iEntity][iSlot] = LookupBone(iEntity, szName);

	return g_iBoneCache[iEntity][iSlot];
}

bool GetCachedHeadPos(int iPlayer, float fOut[3])
{
	if (iPlayer < 1 || iPlayer > MaxClients)
	{
		int iBone = LookupBone(iPlayer, "head_0");
		if (iBone < 0)
			return false;
		float fUnused[3];
		GetBonePosition(iPlayer, iBone, fOut, fUnused);
		fOut[2] += 4.0;
		return true;
	}

	int iTick = GetGameTickCount();
	if (g_iHeadPosTick[iPlayer] == iTick)
	{
		Array_Copy(g_fCachedHeadPos[iPlayer], fOut, 3);
		return true;
	}

	int iBone = GetCachedBone(iPlayer, 0, "head_0");
	if (iBone < 0)
		return false;

	float fUnused[3];
	GetBonePosition(iPlayer, iBone, g_fCachedHeadPos[iPlayer], fUnused);
	g_fCachedHeadPos[iPlayer][2] += 4.0;
	g_iHeadPosTick[iPlayer] = iTick;
	Array_Copy(g_fCachedHeadPos[iPlayer], fOut, 3);
	return true;
}

public void GetBonePosition(int iEntity, int iBone, float fOrigin[3], float fAngles[3])
{
	SDKCall(g_hGetBonePosition, iEntity, iBone, fOrigin, fAngles);
}

public void BotMoveTo(int iClient, float fOrigin[3], RouteType eRouteType)
{
	SDKCall(g_hBotMoveTo, iClient, fOrigin, eRouteType);
}

void SmartBotMoveTo(int iClient, float fNewGoal[3], RouteType eRouteType, float fMinInterval = 1.0)
{
	if (!IsValidClient(iClient))
		return;

	float fNow = GetGameTime();
	float fDistToOldGoal = GetVectorDistance(g_fBotCurrentGoal[iClient], fNewGoal);

	if (fDistToOldGoal > 64.0 || fNow >= g_fBotNextRepathTime[iClient] || g_eBotCurrentRoute[iClient] != eRouteType)
	{
		Array_Copy(fNewGoal, g_fBotCurrentGoal[iClient], 3);
		g_eBotCurrentRoute[iClient] = eRouteType;
		g_fBotNextRepathTime[iClient] = fNow + fMinInterval;
		SDKCall(g_hBotMoveTo, iClient, g_fBotCurrentGoal[iClient], eRouteType);
	}
}

bool BotIsVisible(int iClient, float fPos[3], bool bTestFOV, int iIgnore = -1)
{
	return SDKCall(g_hBotIsVisible, iClient, fPos, bTestFOV, iIgnore);
}

public bool BotIsHiding(int iClient)
{
	return SDKCall(g_hBotIsHiding, iClient);
}

public void BotEquipBestWeapon(int iClient, bool bMustEquip)
{
	SDKCall(g_hBotEquipBestWeapon, iClient, bMustEquip);
}

public void BotSetLookAt(int iClient, const char[] szDesc, const float fPos[3], PriorityType ePri, float fDuration, bool bClearIfClose, float fAngleTolerance, bool bAttack)
{
	SDKCall(g_hBotSetLookAt, iClient, szDesc, fPos, ePri, fDuration, bClearIfClose, fAngleTolerance, bAttack);
}

public bool BotBendLineOfSight(int iClient, const float fEye[3], const float fTarget[3], float fBend[3], float fAngleLimit)
{
	return SDKCall(g_hBotBendLineOfSight, iClient, fEye, fTarget, fBend, fAngleLimit);
}

public void BotThrowGrenade(int iClient, const float fTarget[3])
{
	SDKCall(g_hBotThrowGrenade, iClient, fTarget);
}

void BotOnAudibleEvent(int iBot, Event eEvent, int iPlayer, float fRange, PriorityType ePriority, bool bIsHostile, bool bIsFootstep = false, const float fActualOrigin[3] = NULL_VECTOR)
{
	SDKCall(g_hOnAudibleEvent, iBot, eEvent, iPlayer, fRange, ePriority, bIsHostile, bIsFootstep, fActualOrigin);
}

public int BotGetEnemy(int iClient)
{
	return GetEntDataEnt2(iClient, g_iBotEnemyOffset);
}

public void SetCrosshairCode(Address pCCSPlayerResource, int iClient, const char[] szCode)
{
	SDKCall(g_hSetCrosshairCode, pCCSPlayerResource, iClient, szCode);
}

public void AddMoney(int iClient, int iAmount, bool bTrackChange, bool bItemBought, const char[] szItemName)
{
	SDKCall(g_hAddMoney, iClient, iAmount, bTrackChange, bItemBought, szItemName);
}

void SwitchWeapon(int iClient, int iWeapon)
{
	SDKCall(g_hSwitchWeaponCall, iClient, iWeapon, 0);
}

bool BotTryToRetreat(int iClient, float fMaxRange = 400.0, float fDuration = -1.0)
{
	return SDKCall(g_hTryToRetreat, iClient, fMaxRange, fDuration);
}

bool IsDefaultPistol(const char[] szWeapon)
{
	return strcmp(szWeapon, "weapon_hkp2000") == 0 || strcmp(szWeapon, "weapon_usp_silencer") == 0 || strcmp(szWeapon, "weapon_glock") == 0;
}

public int Sort_BotMoneyDesc(int iIndex1, int iIndex2, Handle hArray, Handle hHndl)
{
    int iEntry1[2], iEntry2[2];
    GetArrayArray(hArray, iIndex1, iEntry1, sizeof(iEntry1));
    GetArrayArray(hArray, iIndex2, iEntry2, sizeof(iEntry2));

    if (iEntry1[1] > iEntry2[1]) return -1;
    if (iEntry1[1] < iEntry2[1]) return 1;
    return 0;
}

bool IsTopBot(const char[] szName)
{
    for (int i = 0; i < sizeof(g_szTopBotNames); i++)
    {
        if (strcmp(szName, g_szTopBotNames[i]) == 0)
            return true;
    }
    return false;
}

bool CanThrowNade(int iClient)
{
	return (GetGameTime() - g_fThrowNadeTimestamp[iClient] > 5.0 && IsValidEntity(GetPlayerWeaponSlot(iClient, CS_SLOT_GRENADE)));
}

int FindLooseBomb()
{
	int iEnt = -1;
	while ((iEnt = FindEntityByClassname(iEnt, "weapon_c4")) != -1)
	{
		int iOwner = GetEntPropEnt(iEnt, Prop_Send, "m_hOwnerEntity");
		if (!IsValidClient(iOwner))
			return iEnt;
	}
	return -1;
}

bool IsEnemyNearBomb()
{
	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsValidClient(i) || !IsPlayerAlive(i) || GetClientTeam(i) != CS_TEAM_CT)
			continue;

		float fPos[3];
		GetClientAbsOrigin(i, fPos);
		if (GetVectorDistance(fPos, g_fBombPos) < 500.0)
			return true;
	}
	return false;
}

int FindNadeByDefIndex(int iClient, const int[] iDefIndices, int iCount)
{
	for (int i = 0; i < iCount; i++)
	{
		int iWeapon = eItems_FindWeaponByDefIndex(iClient, iDefIndices[i]);
		if (IsValidEntity(iWeapon))
			return iWeapon;
	}
	return -1;
}

void TryPickupWeapon(int iClient, char[] szClassname, const int[] iSkipList, int iSkipSize, int iSlot, float fClientEyes[3], float fOrigin[3])
{
    int iWeaponEnt = GetNearestEntity(iClient, szClassname);
    if (!IsValidEntity(iWeaponEnt))
        return;

    int iCurrent = GetPlayerWeaponSlot(iClient, iSlot);
    int iCurrentDef = IsValidEntity(iCurrent) ? GetEntProp(iCurrent, Prop_Send, "m_iItemDefinitionIndex") : 0;

    bool bSkip = false;
    if (iCurrent != -1)
    {
        for (int i = 0; i < iSkipSize; i++)
        {
            if (iCurrentDef == iSkipList[i])
            {
                bSkip = true;
                break;
            }
        }
    }

    if (iCurrent == -1 || !bSkip)
    {
        float fLoc[3];
        GetEntPropVector(iWeaponEnt, Prop_Send, "m_vecOrigin", fLoc);

        if (GetVectorLength(fLoc) != 0.0 && IsPointVisible(fClientEyes, fLoc))
        {
            SmartBotMoveTo(iClient, fLoc, FASTEST_ROUTE, 1.2);

            if (GetVectorDistance(fOrigin, fLoc) < 50.0 && iCurrent != -1)
                CS_DropWeapon(iClient, iCurrent, false);
        }
    }
}

stock void SetupDetour(GameData hGameData, const char[] szConf, HookMode eMode, DHookCallback hCallback)
{
	DynamicDetour hDetour = DynamicDetour.FromConf(hGameData, szConf);
	if (!hDetour.Enable(eMode, hCallback))
		SetFailState("Failed to setup detour for %s", szConf);
	delete hDetour;
}

stock int SetupOffset(GameData hGameConfig, const char[] szName)
{
	int iOffset = hGameConfig.GetOffset(szName);
	if (iOffset == -1)
		SetFailState("Failed to get %s offset.", szName);
	return iOffset;
}

stock Address SetupAddress(GameData hGameConfig, const char[] szName)
{
	Address pAddr = hGameConfig.GetAddress(szName);
	if (!pAddr)
		SetFailState("Failed to get %s address.", szName);
	return pAddr;
}

int GetFriendsWithPrimary(int iClient)
{
	int iCount = 0;
	int iTeam = GetClientTeam(iClient);

	for (int i = 1; i <= MaxClients; i++)
	{
		if (i == iClient || !IsValidClient(i))
			continue;

		if (GetClientTeam(i) != iTeam)
			continue;

		if (IsValidEntity(GetPlayerWeaponSlot(i, CS_SLOT_PRIMARY)))
			iCount++;
	}

	return iCount;
}

public int GetNearestGrenade(int iClient)
{
	if (g_bBombPlanted)
		return -1;

	int iClosestNade = -1;
	int iTeam = GetClientTeam(iClient);
	float fNow = GetGameTime();
	float fOrigin[3], fDistSq, fClosestDistSq = 62500.0; // 250^2

	GetClientAbsOrigin(iClient, fOrigin);

	for (int i = 0; i < g_aNades.Length; i++)
	{
		NadeLineup sNade;
		g_aNades.GetArray(i, sNade);

		if (iTeam != sNade.iTeam)
			continue;

		if ((fNow - sNade.fTimestamp) < 25.0)
			continue;

		fDistSq = GetVectorDistance(fOrigin, sNade.fPos, true);
		if (fDistSq > fClosestDistSq)
			continue;

		// 跨插件查询 eItems 放到所有廉价过滤之后
		int iEntity = eItems_FindWeaponByDefIndex(iClient, sNade.iDefIndex);
		if (!IsValidEntity(iEntity))
			continue;

		iClosestNade = i;
		fClosestDistSq = fDistSq;
	}

	return iClosestNade;
}

stock int GetNearestEntity(int iClient, char[] szClassname)
{
	int iNearestEntity = -1, iEntity = -1;
	float fClientOrigin[3], fEntityOrigin[3], fDistance, fNearestDistance = -1.0;
	
	GetClientAbsOrigin(iClient, fClientOrigin);
	
	while ((iEntity = FindEntityByClassname(iEntity, szClassname)) != -1)
	{
		GetEntPropVector(iEntity, Prop_Send, "m_vecOrigin", fEntityOrigin);
		fDistance = GetVectorDistance(fClientOrigin, fEntityOrigin);
		
		if (fDistance < fNearestDistance || fNearestDistance == -1.0)
		{
			iNearestEntity = iEntity;
			fNearestDistance = fDistance;
		}
	}
	
	return iNearestEntity;
}

stock int ReplaceWeapon(int iClient, int iSlot, const char[] szClass, bool bHandleMoney = false)
{
	if (bHandleMoney)
	{
		char szAlias[64];
		strcopy(szAlias, sizeof(szAlias), szClass);
		ReplaceString(szAlias, sizeof(szAlias), "weapon_", "");
		CSWeaponID eWeaponID = CS_AliasToWeaponID(szAlias);
		if (eWeaponID != CSWeapon_NONE)
		{
			int iPrice = CS_GetWeaponPrice(iClient, eWeaponID);
			AddMoney(iClient, -iPrice, true, true, szClass);
		}
	}

	int iWeapon = GetPlayerWeaponSlot(iClient, iSlot);
	
	if (IsValidEntity(iWeapon))
	{
		if (GetEntPropEnt(iWeapon, Prop_Send, "m_hOwnerEntity") != iClient)
			SetEntPropEnt(iWeapon, Prop_Send, "m_hOwnerEntity", iClient);
		
		CS_DropWeapon(iClient, iWeapon, false, true);
		AcceptEntityInput(iWeapon, "Kill");
	}
	
	iWeapon = GivePlayerItem(iClient, szClass);
	
	if (IsValidEntity(iWeapon))
		EquipPlayerWeapon(iClient, iWeapon);
	
	return iWeapon;
}

bool IsPlayerReloading(int iClient)
{
	if (!IsValidEntity(g_iActiveWeapon[iClient]))
		return false;

	if (GetEntProp(g_iActiveWeapon[iClient], Prop_Data, "m_bInReload"))
		return true;

	if (GetEntProp(g_iActiveWeapon[iClient], Prop_Data, "m_iClip1") == 0)
		return true;

	if (GetEntPropFloat(g_iActiveWeapon[iClient], Prop_Send, "m_flNextPrimaryAttack") > GetGameTime())
		return true;

	return false;
}

public void CheckSniperRetreat(int iUserId)
{
	int iClient = GetClientOfUserId(iUserId);
	if (!IsValidClient(iClient) || !IsPlayerAlive(iClient) || !IsFakeClient(iClient))
		return;

	bool bTargetAlive = IsValidClient(g_iTarget[iClient]) && IsPlayerAlive(g_iTarget[iClient]);
	int iNearbyEnemies = GetEntData(iClient, g_iBotNearbyEnemiesOffset);

	if (bTargetAlive || iNearbyEnemies > 1)
		BotTryToRetreat(iClient, 400.0, 1.5);
}

public void TossCheapDrop(int iUserId)
{
	int iClient = GetClientOfUserId(iUserId);
	if (!IsValidClient(iClient) || !IsPlayerAlive(iClient))
		return;

	int iPrimary = GetPlayerWeaponSlot(iClient, CS_SLOT_PRIMARY);
	if (IsValidEntity(iPrimary))
		CS_DropWeapon(iClient, iPrimary, true);
}

public void BeginQuickSwitch(int iUserId)
{
    int iClient = GetClientOfUserId(iUserId);
    if (!IsValidClient(iClient))
        return;

    SwitchWeapon(iClient, GetPlayerWeaponSlot(iClient, CS_SLOT_KNIFE));
    RequestFrame(FinishQuickSwitch, iUserId);
}

public void FinishQuickSwitch(int iUserId)
{
	int iClient = GetClientOfUserId(iUserId);
	
	if (!IsValidClient(iClient))
		return;
	
	int iWeapon = GetPlayerWeaponSlot(iClient, CS_SLOT_PRIMARY);
	if (IsValidEntity(iWeapon))
		SwitchWeapon(iClient, iWeapon);
}

bool IsDontSwitchActive(int iClient)
{
	return GetGameTime() < g_fDontSwitchUntil[iClient];
}

void SetDontSwitch(int iClient, float fDuration)
{
	float fUntil = GetGameTime() + fDuration;
	if (fUntil > g_fDontSwitchUntil[iClient])
		g_fDontSwitchUntil[iClient] = fUntil;
}

public Action Timer_DontForceThrow(Handle hTimer, any iUserId)
{
	int iClient = GetClientOfUserId(iUserId);
	
	if (IsValidClient(iClient))
	{
		if (g_hDontForceThrowTimer[iClient] == hTimer)
			g_hDontForceThrowTimer[iClient] = null;
		g_bThrowGrenade[iClient] = false;
		BotEquipBestWeapon(iClient, true);
	}
	
	return Plugin_Stop;
}

public void DelayThrow(int iUserId)
{
	int iClient = GetClientOfUserId(iUserId);
	
	if (IsValidClient(iClient))
	{
		g_bThrowGrenade[iClient] = true;
		if (g_hDontForceThrowTimer[iClient] != null)
		{
			KillTimer(g_hDontForceThrowTimer[iClient]);
			g_hDontForceThrowTimer[iClient] = null;
		}
		g_hDontForceThrowTimer[iClient] = CreateTimer(3.0, Timer_DontForceThrow, iUserId, TIMER_FLAG_NO_MAPCHANGE);
	}
}

public void SelectBestTargetPos(int iClient, float fTargetPos[3])
{
	if (!IsValidClient(g_iTarget[iClient]) || !IsPlayerAlive(g_iTarget[iClient]))
		return;

	float fHead[3], fBody[3], fBad[3];
	if (!GetCachedHeadPos(g_iTarget[iClient], fHead))
		return;

	int iSpineBone = GetCachedBone(g_iTarget[iClient], 1, "spine_3");
	if (iSpineBone < 0)
		return;

	bool bShootSpine;
	GetBonePosition(g_iTarget[iClient], iSpineBone, fBody, fBad);

	bool bHeadVisible = BotIsVisible(iClient, fHead, false, -1);
	bool bBodyVisible = bHeadVisible && BotIsVisible(iClient, fBody, false, -1);

	if (bHeadVisible)
	{
		if (bBodyVisible)
		{
			if (!IsValidEntity(g_iActiveWeapon[iClient])) 
				return;

			int iDefIndex = GetEntProp(g_iActiveWeapon[iClient], Prop_Send, "m_iItemDefinitionIndex");

			switch (iDefIndex)
			{
				case DEFIDX_AK47, DEFIDX_AUG, DEFIDX_FAMAS, DEFIDX_GALIL, DEFIDX_M249, DEFIDX_M4A4, DEFIDX_MAC10, DEFIDX_P90, DEFIDX_MP5SD, DEFIDX_UMP45, DEFIDX_XM1014, DEFIDX_BIZON, DEFIDX_MAG7, DEFIDX_NEGEV, DEFIDX_SAWEDOFF, DEFIDX_MP7, DEFIDX_MP9, DEFIDX_NOVA, DEFIDX_SG556, DEFIDX_M4A1S:
				{
					float fTargetDistance = GetVectorDistance(g_fBotOrigin[iClient], fHead);
					if (IsItMyChance(70.0) && fTargetDistance < 2000.0)
						bShootSpine = true;
				}
				case DEFIDX_AWP, DEFIDX_G3SG1, DEFIDX_SCAR20:
				{
					bShootSpine = true;
				}
			}
		}
	}
	else
	{
		// Head wasn't visible, check other bones.
		for (int b = 0; b < sizeof(g_szBoneNames); b++)
		{
			int iBone = GetCachedBone(g_iTarget[iClient], b + 2, g_szBoneNames[b]);
			if (iBone < 0)
				continue;

			GetBonePosition(g_iTarget[iClient], iBone, fHead, fBad);

			if (BotIsVisible(iClient, fHead, false, -1))
				break;
			else
				fHead[2] = 0.0;
		}
	}

	if (bShootSpine)
		Array_Copy(fBody, fTargetPos, 3);
	else
		Array_Copy(fHead, fTargetPos, 3);
}

stock void GetViewVector(const float fVecAngle[3], float fOutPut[3])
{
    fOutPut[0] = Cosine(fVecAngle[1] * FLOAT_PI / 180.0);
    fOutPut[1] = Sine(fVecAngle[1] * FLOAT_PI / 180.0);
    fOutPut[2] = -Sine(fVecAngle[0] * FLOAT_PI / 180.0);
}

stock float AngleNormalize(float fAngle)
{
    fAngle -= RoundToFloor(fAngle / 360.0) * 360.0;

    if (fAngle > 180.0)
        fAngle -= 360.0;
    else if (fAngle < -180.0)
        fAngle += 360.0;

    return fAngle;
}

stock bool IsPointVisible(float fStart[3], float fEnd[3])
{
    TR_TraceRayFilter(fStart, fEnd, MASK_VISIBLE_AND_NPCS, RayType_EndPoint, TraceEntityFilterStuff);
    return TR_GetFraction() >= 0.9;
}

public bool TraceEntityFilterStuff(int iEntity, int iMask)
{
    return iEntity > MaxClients;
}

public bool TraceFilter_Ground(int iEntity, int iContentsMask)
{
	return (iEntity == 0 || iEntity > MaxClients);
}

bool GetGroundHeightNative(const float fPos[3], float &fHeight)
{
	float fStart[3], fEnd[3], fHitPos[3];
	fStart[0] = fPos[0];
	fStart[1] = fPos[1];
	fStart[2] = fPos[2] + 64.0;

	fEnd[0] = fPos[0];
	fEnd[1] = fPos[1];
	fEnd[2] = fPos[2] - 1024.0;

	TR_TraceRayFilter(fStart, fEnd, MASK_SOLID, RayType_EndPoint, TraceFilter_Ground);
	if (TR_DidHit())
	{
		TR_GetEndPosition(fHitPos);
		fHeight = fHitPos[2];
		return true;
	}

	fHeight = fPos[2];
	return false;
}

stock bool ProcessGrenadeThrow(int iClient, float fTarget[3], int iGrenadeEnt = -1)
{
	int iGrenadeSlot = iGrenadeEnt != -1 ? iGrenadeEnt : GetPlayerWeaponSlot(iClient, CS_SLOT_GRENADE);
	if (!IsValidEntity(iGrenadeSlot))
		return false;

	// CPU 优化：一次 SolveGrenadeToss 约 25 次轨迹仿真、上千次 Hull Trace。
	// 原逻辑只有"成功投掷"才进入 5s 冷却，算雷失败时没有任何冷却，
	// 交火期间 SetLookAt 被高频调用（25% 概率触发），会反复满载算雷。
	// 1) 每个 Bot 失败后冷却 2s；2) 全服同一 tick 只允许一个 Bot 算雷，削平峰值。
	// 同一 Bot 在同一 tick 内的第二次调用（原声源点 || 当前声源点 的回退）放行，最多 2 次。
	float fNow = GetGameTime();
	int iTick = GetGameTickCount();
	if (iTick == g_iLastNadeSolveTick)
	{
		if (g_iLastNadeSolveClient != iClient || g_iNadeSolvesThisTick >= 2)
			return false;
	}
	else
	{
		if (fNow < g_fNextNadeSolve[iClient])
			return false;
		g_iLastNadeSolveTick = iTick;
		g_iLastNadeSolveClient = iClient;
		g_iNadeSolvesThisTick = 0;
		g_fNextNadeSolve[iClient] = fNow + NADE_SOLVE_FAIL_COOLDOWN;
	}
	g_iNadeSolvesThisTick++;

	int iNadeDefIndex = GetEntProp(iGrenadeSlot, Prop_Send, "m_iItemDefinitionIndex");

	float fGroundTarget[3];
	fGroundTarget[0] = fTarget[0];
	fGroundTarget[1] = fTarget[1];
	fGroundTarget[2] = fTarget[2];

	float fHeight;
	if (GetGroundHeightNative(fTarget, fHeight))
		fGroundTarget[2] = fHeight;

	float fLookAt[3];
	if (!SolveGrenadeToss(iClient, fGroundTarget, fLookAt, iNadeDefIndex))
		return false;

	Array_Copy(fLookAt, g_fNadeTarget[iClient], 3);
	Array_Copy(fGroundTarget, g_fNadeSolveTarget[iClient], 3);
	GetClientAbsOrigin(iClient, g_fNadeSolvedOrigin[iClient]);
	g_iNadeSolveDefIndex[iClient] = iNadeDefIndex;
	g_bNadeResolved[iClient] = false;
	SwitchWeapon(iClient, iGrenadeSlot);
	RequestFrame(DelayThrow, GetClientUserId(iClient));
	return true;
}

bool SolveGrenadeToss(int iClient, const float fTarget[3], float fLookAt[3], int iNadeDefIndex)
{
	float fEyePos[3];
	GetClientEyePosition(iClient, fEyePos);

	float fDelta[3];
	SubtractVectors(fTarget, fEyePos, fDelta);

	float fTargetDist = GetVectorLength(fDelta);
	if (fTargetDist < 250.0)
		return false;

	float fYaw = ArcTangent2(fDelta[1], fDelta[0]) * 180.0 / FLOAT_PI;
	float fGrav = g_cvGravity.FloatValue * 0.4;
	float fThrowSpeed = 750.0 * 0.9;

	float fBestDist = 999999.0;
	float fBestPitch = 0.0;

	// 粗测：角度步长优化为 8.0 度（原3.0，51次循环骤降至18次）
	for (float fPitch = -70.0; fPitch <= 70.0; fPitch += 8.0)
	{
		float fLaunchPitch = -10.0 + fPitch + FloatAbs(fPitch) * 10.0 / 90.0;

		float fLandPos[3];
		SimulateGrenade(fEyePos, fYaw, fLaunchPitch, fThrowSpeed, fGrav, iNadeDefIndex, fLandPos);

		float fDist = GetVectorDistance(fLandPos, fTarget);
		if (fDist < fBestDist)
		{
			fBestDist = fDist;
			fBestPitch = fPitch;
		}
	}

	if (fBestDist > 500.0)
		return false;

	// 精测：细化搜索（步长 1.5 度）
	for (float fPitch = fBestPitch - 4.0; fPitch <= fBestPitch + 4.0; fPitch += 1.5)
	{
		float fLaunchPitch = -10.0 + fPitch + FloatAbs(fPitch) * 10.0 / 90.0;

		float fLandPos[3];
		SimulateGrenade(fEyePos, fYaw, fLaunchPitch, fThrowSpeed, fGrav, iNadeDefIndex, fLandPos);

		float fDist = GetVectorDistance(fLandPos, fTarget);
		if (fDist < fBestDist)
		{
			fBestDist = fDist;
			fBestPitch = fPitch;
		}
	}

	if (fBestDist > 200.0)
		return false;

	float fFinalLandPos[3];
	float fFinalLaunchPitch = -10.0 + fBestPitch + FloatAbs(fBestPitch) * 10.0 / 90.0;
	SimulateGrenade(fEyePos, fYaw, fFinalLaunchPitch, fThrowSpeed, fGrav, iNadeDefIndex, fFinalLandPos);

	fFinalLandPos[2] += 10.0;
	float fTargetRaised[3];
	fTargetRaised[0] = fTarget[0];
	fTargetRaised[1] = fTarget[1];
	fTargetRaised[2] = fTarget[2] + 10.0;

	if (!IsPointVisible(fFinalLandPos, fTargetRaised))
		return false;

	float fDir[3], fAngles[3];
	fAngles[0] = fBestPitch;
	fAngles[1] = fYaw;
	fAngles[2] = 0.0;
	GetAngleVectors(fAngles, fDir, NULL_VECTOR, NULL_VECTOR);

	fLookAt[0] = fEyePos[0] + fDir[0] * 1000.0;
	fLookAt[1] = fEyePos[1] + fDir[1] * 1000.0;
	fLookAt[2] = fEyePos[2] + fDir[2] * 1000.0;

	return true;
}

void SimulateGrenade(const float fEyePos[3], float fYaw, float fLaunchPitch, float fSpeed, float fGravity, int iNadeDefIndex, float fEndPos[3])
{
	float fAngles[3], fDir[3];
	fAngles[0] = fLaunchPitch;
	fAngles[1] = fYaw;
	fAngles[2] = 0.0;

	GetAngleVectors(fAngles, fDir, NULL_VECTOR, NULL_VECTOR);
	NormalizeVector(fDir, fDir);

	float fVel[3], fPos[3], fNext[3];
	fVel[0] = fDir[0] * fSpeed;
	fVel[1] = fDir[1] * fSpeed;
	fVel[2] = fDir[2] * fSpeed;

	// Trace 22 units forward from eye, back up 6 units
	float fSpawn[3];
	fSpawn[0] = fEyePos[0] + fDir[0] * 22.0;
	fSpawn[1] = fEyePos[1] + fDir[1] * 22.0;
	fSpawn[2] = fEyePos[2] + fDir[2] * 22.0;

	float fMins[3] = {-2.0, -2.0, -2.0};
	float fMaxs[3] = {2.0, 2.0, 2.0};

	TR_TraceHullFilter(fEyePos, fSpawn, fMins, fMaxs, MASK_SOLID, TraceEntityFilterStuff);
	float fFrac = TR_GetFraction();
	TR_GetEndPosition(fPos);

	// Only back up if we have enough room (don't push behind eyes)
	if (fFrac * 22.0 > 6.0)
	{
		fPos[0] -= fDir[0] * 6.0;
		fPos[1] -= fDir[1] * 6.0;
		fPos[2] -= fDir[2] * 6.0;
	}

	float fDt = 0.04; // 25Hz 离散采样步长，大幅降低微观逐Tick碰撞开销
	int iBounces;
	float fDetonateTime = GetNadeDetonateTime(iNadeDefIndex);
	float fThinkInterval = (iNadeDefIndex == DEFIDX_MOLOTOV || iNadeDefIndex == DEFIDX_INCENDIARY) ? 0.1 : 0.2;
	float fNextThink = fThinkInterval;
	float fMolotovMaxSlopeZ = Cosine(DegToRad(g_cvMolotovMaxSlope.FloatValue));

	for (float t = 0.0; t <= 4.0; t += fDt) // 手雷最大飞行时间上限截断为 4.0s（杜绝 60.0s 极端死循环，计算量暴降 93%）
	{
		float fNewVelZ = fVel[2] - fGravity * fDt;
		float fAvgVelZ = (fVel[2] + fNewVelZ) * 0.5;

		float fMove[3];
		fMove[0] = fVel[0] * fDt;
		fMove[1] = fVel[1] * fDt;
		fMove[2] = fAvgVelZ * fDt;
		fVel[2] = fNewVelZ;

		fNext[0] = fPos[0] + fMove[0];
		fNext[1] = fPos[1] + fMove[1];
		fNext[2] = fPos[2] + fMove[2];

		TR_TraceHullFilter(fPos, fNext, fMins, fMaxs, MASK_SHOT_HULL, TraceEntityFilterStuff);

		if (TR_GetFraction() != 1.0)
		{
			float fFraction = TR_GetFraction();
			TR_GetEndPosition(fNext);

			float fNormal[3];
			TR_GetPlaneNormal(INVALID_HANDLE, fNormal);
			int iHitEnt = TR_GetEntityIndex();

			// Molotov/incendiary ground detonation
			if ((iNadeDefIndex == DEFIDX_MOLOTOV || iNadeDefIndex == DEFIDX_INCENDIARY) && fNormal[2] >= fMolotovMaxSlopeZ)
			{
				if (iHitEnt == 0 || !IsValidClient(iHitEnt))
				{
					Array_Copy(fNext, fEndPos, 3);
					return;
				}
			}

			// Reflect velocity (PhysicsClipVelocity with overbounce 2.0)
			float fDot = GetVectorDotProduct(fVel, fNormal);
			fVel[0] -= 2.0 * fDot * fNormal[0];
			fVel[1] -= 2.0 * fDot * fNormal[1];
			fVel[2] -= 2.0 * fDot * fNormal[2];

			// STOP_EPSILON - zero out tiny velocity components
			for (int i = 0; i < 3; i++)
			{
				if (fVel[i] > -0.1 && fVel[i] < 0.1)
					fVel[i] = 0.0;
			}

			// Apply elasticity
			float fElasticity = 0.45;
			if (iHitEnt > 0)
			{
				if (IsValidClient(iHitEnt))
					fElasticity *= 0.3;
				else if (HasEntProp(iHitEnt, Prop_Send, "m_flElasticity"))
					fElasticity *= GetEntPropFloat(iHitEnt, Prop_Send, "m_flElasticity");
			}

			if (fElasticity > 0.9)
				fElasticity = 0.9;

			ScaleVector(fVel, fElasticity);

			// Speed dampening on floor hits at high speed
			if (fNormal[2] > 0.7)
			{
				float fSpeedSq = GetVectorDotProduct(fVel, fVel);
				if (fSpeedSq > 96000.0)
				{
					float fVelNorm[3];
					NormalizeVector(fVel, fVelNorm);
					float fDotClamp = GetVectorDotProduct(fVelNorm, fNormal);
					if (fDotClamp > 0.5)
						ScaleVector(fVel, 1.0 - fDotClamp + 0.5);
				}

				if (fSpeedSq < 400.0) // 20^2
				{
					fVel[0] = 0.0;
					fVel[1] = 0.0;
					fVel[2] = 0.0;
					Array_Copy(fNext, fEndPos, 3);
					return;
				}
			}

			// Continue for remainder of tick (traced re-push)
			float fRemaining = (1.0 - fFraction) * fDt;
			if (fRemaining > 0.0)
			{
				float fPush[3];
				fPush[0] = fNext[0] + fVel[0] * fRemaining;
				fPush[1] = fNext[1] + fVel[1] * fRemaining;
				fPush[2] = fNext[2] + fVel[2] * fRemaining;

				TR_TraceHullFilter(fNext, fPush, fMins, fMaxs, MASK_SHOT_HULL, TraceEntityFilterStuff);
				TR_GetEndPosition(fNext);
			}

			iBounces++;
			if (iBounces > 20)
			{
				Array_Copy(fNext, fEndPos, 3);
				return;
			}
		}

		Array_Copy(fNext, fPos, 3);

		// Think-based detonation
		if (t >= fNextThink)
		{
			switch (iNadeDefIndex)
			{
				case DEFIDX_HE, DEFIDX_FLASH:
				{
					if (t >= fDetonateTime)
					{
						Array_Copy(fPos, fEndPos, 3);
						return;
					}
				}
				case DEFIDX_SMOKE:
				{
					if (GetVectorDotProduct(fVel, fVel) <= 0.01) // 0.1^2
					{
						Array_Copy(fPos, fEndPos, 3);
						return;
					}
				}
				case DEFIDX_DECOY:
				{
					if (GetVectorDotProduct(fVel, fVel) < 0.04) // 0.2^2
					{
						Array_Copy(fPos, fEndPos, 3);
						return;
					}
				}
				case DEFIDX_MOLOTOV, DEFIDX_INCENDIARY:
				{
					if (t >= fDetonateTime)
					{
						Array_Copy(fPos, fEndPos, 3);
						return;
					}
				}
			}
			fNextThink = t + fThinkInterval;
		}
	}

	Array_Copy(fPos, fEndPos, 3);
}

float GetNadeDetonateTime(int iNadeDefIndex)
{
	switch (iNadeDefIndex)
	{
		case DEFIDX_HE, DEFIDX_FLASH:
			return 1.5;
		case DEFIDX_MOLOTOV, DEFIDX_INCENDIARY:
			return g_cvMolotovDetonateTime.FloatValue;
	}
	return 60.0; // smoke/decoy detonate by velocity, not time
}

stock bool LineGoesThroughSmoke(const float fFrom[3], const float fTo[3])
{	
    return SDKCall(g_hIsLineBlockedBySmoke, g_pTheBots, fFrom, fTo);
}

stock bool IsRifleOrHeavy(int iDefIndex)
{
	switch (iDefIndex)
	{
		case DEFIDX_AK47, DEFIDX_AUG, DEFIDX_FAMAS, DEFIDX_GALIL, DEFIDX_M249, DEFIDX_M4A4, DEFIDX_NEGEV, DEFIDX_SG556, DEFIDX_M4A1S:
			return true;
	}
	return false;
}

stock bool IsSprayWeapon(int iDefIndex)
{
	switch (iDefIndex)
	{
		case DEFIDX_MAC10, DEFIDX_P90, DEFIDX_MP5SD, DEFIDX_UMP45, DEFIDX_XM1014, DEFIDX_BIZON, DEFIDX_MP7, DEFIDX_MP9:
			return true;
	}
	return false;
}

int GetTeamAverageMoney(int iTeam)
{
	int iTotal, iCount;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsValidClient(i) || !IsPlayerAlive(i) || GetClientTeam(i) != iTeam)
			continue;

		iTotal += GetEntProp(i, Prop_Send, "m_iAccount");
		iCount++;
	}
	return iCount > 0 ? iTotal / iCount : 0;
}

stock bool IsSafe(int iClient)
{
	return IsFakeClient(iClient) && (GetGameTime() - g_fFreezeTimeEnd) < GetEntDataFloat(iClient, g_iBotSafeTimeOffset);
}

stock TaskType GetTask(int iClient)
{
    return IsFakeClient(iClient) ? view_as<TaskType>(GetEntData(iClient, g_iBotTaskOffset)) : view_as<TaskType>(-1);
}

stock void SetTask(int iClient, TaskType eTask)
{
	if (!IsFakeClient(iClient))
		return;

	SetEntData(iClient, g_iBotTaskOffset, eTask);
}

stock DispositionType GetDisposition(int iClient)
{
    return IsFakeClient(iClient) ? view_as<DispositionType>(GetEntData(iClient, g_iBotDispositionOffset)) : view_as<DispositionType>(-1);
}

stock void SetDisposition(int iClient, DispositionType eDisposition)
{
	if(!IsFakeClient(iClient))
		return;
		
	SetEntData(iClient, g_iBotDispositionOffset, eDisposition);
}

stock void SetPlayerTeammateColor(int iClient)
{
	if (GetClientTeam(iClient) <= CS_TEAM_SPECTATOR)
		return;

	if (g_iPlayerColor[iClient] > -1)
		return;

	for (int iColor = 0; iColor < 5; iColor++)
	{
		bool bColorTaken = false;

		for (int iOther = 1; iOther <= MaxClients; iOther++)
		{
			if (!IsValidClient(iOther))
				continue;

			if (GetClientTeam(iOther) != GetClientTeam(iClient))
				continue;

			if (g_iPlayerColor[iOther] == iColor && iOther != iClient)
			{
				bColorTaken = true;
				break;
			}
		}

		if (!bColorTaken)
		{
			g_iPlayerColor[iClient] = iColor;
			return;
		}
	}

	g_iPlayerColor[iClient] = -1;
}

public void AutoStop(int iClient, float fVel[3], float fAngles[3])
{
    float fPlayerVelocity[3], fVelAngle[3];
    GetEntPropVector(iClient, Prop_Data, "m_vecAbsVelocity", fPlayerVelocity);

    float fSpeed = GetVectorLength(fPlayerVelocity);
    if (fSpeed < 1.0)
        return;

    GetVectorAngles(fPlayerVelocity, fVelAngle);
    fVelAngle[1] = fAngles[1] - fVelAngle[1];

    float fDirForward[3];
    GetAngleVectors(fVelAngle, fDirForward, NULL_VECTOR, NULL_VECTOR);

    fVel[0] = -fDirForward[0] * fSpeed;
    fVel[1] = -fDirForward[1] * fSpeed;
}

stock int GetNumWinsToClinch()
{
	int iOvertimePlaying = GameRules_GetProp("m_nOvertimePlaying");
	int iMaxRounds = g_cvMaxRounds.IntValue;
	bool bCanClinch = g_cvCanClinch.BoolValue;
	int iOvertimeMaxRounds = g_cvOTMaxRounds.IntValue;
	
	return (iMaxRounds > 0 && bCanClinch) ? (iMaxRounds / 2) + 1 + iOvertimePlaying * (iOvertimeMaxRounds / 2) : -1;
}

stock bool IsTeamForcing(int iTeam)
{
	return (iTeam == CS_TEAM_T) ? g_bForceT : g_bForceCT;
}

stock bool IsResetRound()
{
	int iMaxRounds = g_cvMaxRounds.IntValue;
	if (g_iCurrentRound == 0 || g_iCurrentRound == iMaxRounds / 2)
		return true;

	int iOTHalf = g_cvOTMaxRounds.IntValue / 2;
	if (iOTHalf > 0 && g_iCurrentRound >= iMaxRounds && (g_iCurrentRound - iMaxRounds) % iOTHalf == 0)
		return true;

	return false;
}

stock bool IsItMyChance(float fChance)
{
    return (fChance > 0.0) && (Math_GetRandomFloat(0.0, 100.0) <= fChance);
}

stock bool IsValidClient(int iClient)
{
	return (iClient > 0 && iClient <= MaxClients && IsClientConnected(iClient) && IsClientInGame(iClient) && !IsClientSourceTV(iClient));
}

void SetNadeTimestamp(int iIndex, float fTime)
{
	NadeLineup sNade;
	g_aNades.GetArray(iIndex, sNade);
	sNade.fTimestamp = fTime;
	g_aNades.SetArray(iIndex, sNade);
}

void ResetNadeTimestamps()
{
	for (int i = 0; i < g_aNades.Length; i++)
	{
		NadeLineup sNade;
		g_aNades.GetArray(i, sNade);
		sNade.fTimestamp = 0.0;
		g_aNades.SetArray(i, sNade);
	}
}

// =====================================================================
// 战术指挥：sm_mark（鼠标中键）
//   1. 读地图的两个 func_bomb_target 作为 A/B 点
//   2. 以玩家为原点，算「标记方向」与「到 A 方向」「到 B 方向」的夹角
//   3. 夹角更小的那个点就是目标（墙挡不住方向判定）
//   4. 4 秒内连按 Nth 次 → 派 N 个队友过去（带包优先，其余按距离近的）
// =====================================================================

// func_bomb_target 是 brush 实体：多数地图上它的 m_vecOrigin 就是 (0,0,0)，
// 直接拿它会让 A/B 两点完全重合，cosA == cosB，sm_mark 永远走"方向不明确"分支。
// 这里按可靠性依次回退：m_vecAbsOrigin → m_vecOrigin → 碰撞包围盒中点。
static bool IsTinyVec(const float fVec[3])
{
    return (FloatAbs(fVec[0]) < 0.5 && FloatAbs(fVec[1]) < 0.5 && FloatAbs(fVec[2]) < 0.5);
}

// 把一个悬空的坐标垂直投射到地面。
// 只用于"让 bot 走到包点"这类需要真实落点的地方；角度计算不受影响。
static void SnapToFloor(float fPos[3])
{
    float fStart[3], fEnd[3];
    fStart[0] = fPos[0]; fStart[1] = fPos[1]; fStart[2] = fPos[2] + 64.0;
    fEnd[0]   = fPos[0]; fEnd[1]   = fPos[1]; fEnd[2]   = fPos[2] - 1024.0;

    TR_TraceRayFilter(fStart, fEnd, MASK_SOLID, RayType_EndPoint, TraceFilter_Ground);
    if (TR_DidHit())
    {
        float fHit[3];
        TR_GetEndPosition(fHit);
        fPos[0] = fHit[0];
        fPos[1] = fHit[1];
        fPos[2] = fHit[2] + 8.0;   // 抬高 8 单位，避免落点嵌进地面
    }
}

static void GetBombSiteCenter(int iEnt, float fOut[3])
{
    fOut[0] = 0.0; fOut[1] = 0.0; fOut[2] = 0.0;

    // 1) datamap：brush 模型的绝对原点，通常就是包围盒中心
    if (HasEntProp(iEnt, Prop_Data, "m_vecAbsOrigin"))
    {
        float fAbs[3];
        fAbs[0] = 0.0; fAbs[1] = 0.0; fAbs[2] = 0.0;
        GetEntPropVector(iEnt, Prop_Data, "m_vecAbsOrigin", fAbs);
        if (!IsTinyVec(fAbs))
        {
            fOut[0] = fAbs[0]; fOut[1] = fAbs[1]; fOut[2] = fAbs[2];
            return;
        }
    }

    // 2) sendprop origin
    float fOrg[3];
    fOrg[0] = 0.0; fOrg[1] = 0.0; fOrg[2] = 0.0;
    if (HasEntProp(iEnt, Prop_Send, "m_vecOrigin"))
        GetEntPropVector(iEnt, Prop_Send, "m_vecOrigin", fOrg);

    if (!IsTinyVec(fOrg))
    {
        fOut[0] = fOrg[0]; fOut[1] = fOrg[1]; fOut[2] = fOrg[2];
        return;
    }

    // 3) 局部包围盒中点 + origin
    float fMins[3], fMaxs[3];
    fMins[0] = 0.0; fMins[1] = 0.0; fMins[2] = 0.0;
    fMaxs[0] = 0.0; fMaxs[1] = 0.0; fMaxs[2] = 0.0;
    if (HasEntProp(iEnt, Prop_Send, "m_vecMins"))
        GetEntPropVector(iEnt, Prop_Send, "m_vecMins", fMins);
    if (HasEntProp(iEnt, Prop_Send, "m_vecMaxs"))
        GetEntPropVector(iEnt, Prop_Send, "m_vecMaxs", fMaxs);

    for (int k = 0; k < 3; k++)
        fOut[k] = fOrg[k] + (fMins[k] + fMaxs[k]) * 0.5;

    // 全部失败：至少保留 origin，不要留零值
    if (IsTinyVec(fOut))
    {
        fOut[0] = fOrg[0]; fOut[1] = fOrg[1]; fOut[2] = fOrg[2];
    }
}

void DetectBombsites()
{
    g_bSitesReady = false;
    g_iMarkCount = 0;
    g_fLastMark = 0.0;
    Array_Fill(g_iSquadTarget, MAXPLAYERS + 1, 0);
    Array_Fill(g_fLastMoveIssue, MAXPLAYERS + 1, 0.0);
    Array_Fill(g_fSquadLastDist, MAXPLAYERS + 1, 0.0);
    Array_Fill(g_iSquadStall, MAXPLAYERS + 1, 0);

    int iFound = 0;
    int iEnt = -1;
    while ((iEnt = FindEntityByClassname(iEnt, "func_bomb_target")) != -1)
    {
        float fPos[3];
        GetBombSiteCenter(iEnt, fPos);
        // func_bomb_target 的 origin 是笔刷体积中心，通常悬在半空（实测 A 点 z=144）。
        // 把 bot 派到空中点，导航找不到落点就会原地打转，所以先垂直投射落到地面。
        SnapToFloor(fPos);

        // 逐个打印，用来判断"只探到 1 个包点"是地图本身只有一个，
        // 还是探测逻辑漏了（正常 de_ 图应该有 2 条）
        LogMessage("[sm_mark] bomb_target #%d  ent=%d  origin=(%.1f, %.1f, %.1f)",
                   iFound, iEnt, fPos[0], fPos[1], fPos[2]);

        if (iFound == 0)
        {
            g_fSiteA[0] = fPos[0]; g_fSiteA[1] = fPos[1]; g_fSiteA[2] = fPos[2];
        }
        else if (iFound == 1)
        {
            g_fSiteB[0] = fPos[0]; g_fSiteB[1] = fPos[1]; g_fSiteB[2] = fPos[2];
        }
        iFound++;
        if (iFound >= 2)
            break;
    }

    // 只有一个包点时把 B 点设成 A 点，避免 sm_mark 用未初始化坐标做夹角计算
    if (iFound == 1)
    {
        g_fSiteB[0] = g_fSiteA[0]; g_fSiteB[1] = g_fSiteA[1]; g_fSiteB[2] = g_fSiteA[2];
    }

    g_bSitesReady = (iFound >= 1);

    if (iFound >= 1)
    {
        LogMessage("[sm_mark] 包点 A = (%.1f, %.1f, %.1f)  B = (%.1f, %.1f, %.1f)  count=%d",
                   g_fSiteA[0], g_fSiteA[1], g_fSiteA[2],
                   g_fSiteB[0], g_fSiteB[1], g_fSiteB[2], iFound);
    }
}

// CS:GO 里通过 bind 或控制台直接输入时，RegConsoleCmd 的 client 参数是 0
// （命令走服务器控制台通道，不带玩家 index）。
// 本地 listen server 只有一个真人，直接解析成他；不唯一就放弃，避免误派别人的兵。
static int FindLocalPlayer()
{
    int iFound = 0;
    int iCount = 0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientConnected(i) || IsFakeClient(i))
            continue;

        iFound = i;
        iCount++;
    }

    return (iCount == 1) ? iFound : 0;
}

public Action Command_Mark(int client, int args)
{
    // client == 0 是 bind / 控制台的常态，必须先解析，否则整条命令等于不存在
    if (client < 1 || client > MaxClients)
    {
        int iResolved = FindLocalPlayer();
        if (iResolved == 0)
        {
            PrintToServer("[sm_mark] 无法确定操作者（client=%d，且真人玩家数不为 1）", client);
            return Plugin_Handled;
        }
        PrintToServer("[sm_mark] client=%d → 已解析为本地玩家 slot=%d", client, iResolved);
        client = iResolved;
    }

    if (IsFakeClient(client))
    {
        PrintToServer("[sm_mark] 忽略 bot 的调用（client=%d）", client);
        return Plugin_Handled;
    }

    // 无条件回显到服务器控制台：listen server 下玩家自己的控制台就能看到。
    // 用来区分"命令没执行"和"执行了但只看聊天框没看见"。
    PrintToServer("[sm_mark] 触发 client=%d args=%d sitesReady=%d alive=%d",
                  client, args, g_bSitesReady ? 1 : 0, IsPlayerAlive(client) ? 1 : 0);

    // sm plugins reload 之后 OnMapStart 不会再触发，包点表是空的。
    // 这里懒加载一次，省得为了用 sm_mark 还要 changelevel 打断当前局。
    if (!g_bSitesReady)
        DetectBombsites();

    if (!g_bSitesReady)
    {
        PrintToChat(client, "\x04[战术]\x01 这张图没有包点，无法指挥");
        PrintToServer("[sm_mark] 中断：sitesReady=false（懒加载后仍无包点）");
        return Plugin_Handled;
    }

    if (!IsPlayerAlive(client))
    {
        PrintToChat(client, "\x04[战术]\x01 死了不能标记");
        PrintToServer("[sm_mark] 中断：玩家已死亡");
        return Plugin_Handled;
    }

    // ---- 1. 取标记方向 ----
    // 直接用视线朝向当方向向量（GetAngleVectors 返回的必然是单位向量）。
    // 以前的写法是"射线落点 - 眼睛"：落点贴在墙上时这个向量会退化趋零，
    // normalize 之后 cos 比较全部失效，(cosA > cosB) 恒为 false，于是永远判成 B 点。
    float fEye[3], fAng[3], fMark[3];
    GetClientEyePosition(client, fEye);
    GetClientEyeAngles(client, fAng);
    GetAngleVectors(fAng, fMark, NULL_VECTOR, NULL_VECTOR);

    // ---- 2. 站在包点上的保护 ----
    // 必须用归一化【之前】的真实距离判断。
    // 老代码在 NormalizeVector 之后才 GetVectorLength，结果恒为 1.0；
    // 而单精度误差常让它变成 0.99999994，(fLen < 1.0) 成立，
    // 于是"瞄哪儿都说你站在包点上"，大约一半概率误触发。
    float fDistA = GetVectorDistance(fEye, g_fSiteA);
    float fDistB = GetVectorDistance(fEye, g_fSiteB);
    if (fDistA < 150.0 || fDistB < 150.0)
    {
        PrintToChat(client, "\x04[战术]\x01 你正站在包点上（距 A \x03%.0f\x01，距 B \x03%.0f\x01），走开几步再标记",
                    fDistA, fDistB);
        PrintToServer("[sm_mark] 中断：玩家在包点上 distA=%.2f distB=%.2f", fDistA, fDistB);
        return Plugin_Handled;
    }

    float fA[3], fB[3];
    for (int i = 0; i < 3; i++)
    {
        fA[i] = g_fSiteA[i] - fEye[i];
        fB[i] = g_fSiteB[i] - fEye[i];
    }
    NormalizeVector(fA, fA);
    NormalizeVector(fB, fB);

    float cosA = GetVectorDotProduct(fMark, fA);
    float cosB = GetVectorDotProduct(fMark, fB);

    // 只探到 1 个包点（或者两个包点重合）时，A/B 夹角判定没有意义：
    // cosA 恒等于 cosB，永远命中"方向不明确"然后一个兵都不派。
    // 这种图直接派往那个唯一的点。
    bool bSingle = (GetVectorDistance(g_fSiteA, g_fSiteB) < 64.0);

    int iSite = 1;
    if (!bSingle)
    {
        if (FloatAbs(cosA - cosB) < 0.15)
        {
            PrintToChat(client, "\x04[战术]\x01 方向不明确（接近中线，cosA=%.2f cosB=%.2f），未派兵", cosA, cosB);
            PrintToServer("[sm_mark] 中断：方向不明确 cosA=%.3f cosB=%.3f diff=%.3f",
                          cosA, cosB, FloatAbs(cosA - cosB));
            return Plugin_Handled;
        }
        iSite = (cosA > cosB) ? 1 : 2;   // 1=A 2=B
    }

    // ---- 3. 连按计数（4 秒窗口）----
    float fNow = GetGameTime();
    if (fNow - g_fLastMark > 4.0)
        g_iMarkCount = 0;
    g_fLastMark = fNow;
    g_iMarkCount = (g_iMarkCount % 4) + 1;

    int iWant = g_iMarkCount;
    int iAssigned = AssignSquad(client, iSite, iWant);

    char szSite[24];
    if (bSingle)
        strcopy(szSite, sizeof(szSite), "唯一包点");
    else
        strcopy(szSite, sizeof(szSite), (iSite == 1) ? "A点" : "B点");
    PrintToChat(client, "\x04[战术]\x01 派 \x03%d\x01 人前往 \x03%s\x01（第 %d 次标记）",
                iAssigned, szSite, g_iMarkCount);
    PrintToServer("[sm_mark] OK site=%s markCount=%d assigned=%d target=(%.0f,%.0f,%.0f) cosA=%.3f cosB=%.3f",
                  szSite, g_iMarkCount, iAssigned,
                  (iSite == 1) ? g_fSiteA[0] : g_fSiteB[0],
                  (iSite == 1) ? g_fSiteA[1] : g_fSiteB[1],
                  (iSite == 1) ? g_fSiteA[2] : g_fSiteB[2],
                  cosA, cosB);

    return Plugin_Handled;
}

// 诊断：打印三个高频开关的当前状态，便于确认测试组合
public Action Command_BSStatus(int client, int args)
{
    PrintToServer("===== bot_stuff 高频开关 =====");
    PrintToServer("  bs_think   = %d  (每帧 SDKHook_ThinkPost)",
                  g_cvEnableThink    != null ? g_cvEnableThink.IntValue    : -1);
    PrintToServer("  bs_timers  = %d  (0.5~1s 重复 timer)",
                  g_cvEnableTimers   != null ? g_cvEnableTimers.IntValue   : -1);
    PrintToServer("  bs_detours = %d  (6 个 DHook detour)",
                  g_cvEnableDetours  != null ? g_cvEnableDetours.IntValue  : -1);
    PrintToServer("  修改后需 changelevel 生效");

    if (client > 0 && client <= MaxClients)
        PrintToChat(client, "\x04[bot_stuff]\x01 开关状态已输出到控制台");

    return Plugin_Handled;
}

// 诊断：把包点坐标、标记计数、每个 bot 的队伍/存活/指派状态全打到服务器控制台。
// listen server 下 PrintToServer 会直接显示在玩家自己的控制台里。
public Action Command_MarkStatus(int client, int args)
{
    PrintToServer("===== sm_mark 状态 =====");
    PrintToServer("sitesReady=%d  A=(%.0f, %.0f, %.0f)  B=(%.0f, %.0f, %.0f)",
                  g_bSitesReady ? 1 : 0,
                  g_fSiteA[0], g_fSiteA[1], g_fSiteA[2],
                  g_fSiteB[0], g_fSiteB[1], g_fSiteB[2]);
    PrintToServer("markCount=%d  lastMark=%.2f", g_iMarkCount, g_fLastMark);

    int iFake = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsValidClient(i))
            continue;

        if (IsFakeClient(i))
            iFake++;

        PrintToServer("  slot %2d  fake=%d  team=%d  alive=%d  squad=%d",
                      i, IsFakeClient(i) ? 1 : 0, GetClientTeam(i),
                      IsPlayerAlive(i) ? 1 : 0, g_iSquadTarget[i]);
    }
    PrintToServer("bots=%d", iFake);

    if (client > 0 && client <= MaxClients)
        PrintToChat(client, "\x04[战术]\x01 诊断信息已输出到控制台");

    return Plugin_Handled;
}

// A/B 标签是靠 func_bomb_target 的实体遍历顺序硬分的，和地图上真实的 A/B 没有必然关系。
// 如果发现标记方向是对的、但聊天框里的 A/B 说反了，执行一次 sm_mark_swap 换过来。
// 每张图各自独立（换图会重新探测，需要再换一次）。
public Action Command_MarkSwap(int client, int args)
{
    if (!g_bSitesReady)
        DetectBombsites();

    if (!g_bSitesReady)
    {
        PrintToServer("[sm_mark_swap] 中断：这张图没有包点");
        return Plugin_Handled;
    }

    float fTmp[3];
    for (int i = 0; i < 3; i++)
    {
        fTmp[i]     = g_fSiteA[i];
        g_fSiteA[i] = g_fSiteB[i];
        g_fSiteB[i] = fTmp[i];
    }

    LogMessage("[sm_mark_swap] A/B 已交换：A = (%.1f, %.1f, %.1f)  B = (%.1f, %.1f, %.1f)",
               g_fSiteA[0], g_fSiteA[1], g_fSiteA[2],
               g_fSiteB[0], g_fSiteB[1], g_fSiteB[2]);

    int iTo = (client >= 1 && client <= MaxClients) ? client : FindLocalPlayer();
    if (iTo != 0)
    {
        PrintToChat(iTo, "\x04[战术]\x01 A/B 标签已交换，再标一次验证");
        PrintToServer("[sm_mark_swap] 完成后 A = (%.1f, %.1f, %.1f)  B = (%.1f, %.1f, %.1f)",
                      g_fSiteA[0], g_fSiteA[1], g_fSiteA[2],
                      g_fSiteB[0], g_fSiteB[1], g_fSiteB[2]);
    }
    return Plugin_Handled;
}

// 从玩家同队的存活 bot 里挑 n 个派往 iSite；带包者优先，其余按距离近的
int AssignSquad(int client, int iSite, int iWant)
{
    int iTeam = GetClientTeam(client);
    int iBots[MAXPLAYERS];
    int iCount = 0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == client)
            continue;
        if (!IsValidClient(i) || !IsFakeClient(i))
            continue;
        if (GetClientTeam(i) != iTeam || !IsPlayerAlive(i))
            continue;
        iBots[iCount++] = i;
    }

    if (iCount == 0)
        return 0;

    float fTarget[3];
    if (iSite == 1)
    {
        fTarget[0] = g_fSiteA[0]; fTarget[1] = g_fSiteA[1]; fTarget[2] = g_fSiteA[2];
    }
    else
    {
        fTarget[0] = g_fSiteB[0]; fTarget[1] = g_fSiteB[1]; fTarget[2] = g_fSiteB[2];
    }

    // 按到目标点距离升序冒泡
    for (int i = 0; i < iCount - 1; i++)
    {
        for (int j = i + 1; j < iCount; j++)
        {
            float fP1[3], fP2[3];
            GetClientAbsOrigin(iBots[i], fP1);
            GetClientAbsOrigin(iBots[j], fP2);
            if (GetVectorDistance(fP1, fTarget) > GetVectorDistance(fP2, fTarget))
            {
                int iTmp = iBots[i];
                iBots[i] = iBots[j];
                iBots[j] = iTmp;
            }
        }
    }

    // 带 C4 的 bot 必须入选。
    // 注意：CS:GO 的玩家实体上并没有 m_bHasC4 这个 sendprop，
    // 对 player slot 读它会抛 "Property m_bHasC4 not found"。
    // 正确做法与 FindLooseBomb 一致：遍历 weapon_c4 实体、看它的 owner 是否在候选列表里。
    int iCarrier = FindSquadC4Carrier(iCount, iBots);

    int iAssigned = 0;
    if (iCarrier != 0)
    {
        MoveBotToSite(iCarrier, iSite, fTarget);
        iAssigned++;
    }

    for (int i = 0; i < iCount && iAssigned < iWant; i++)
    {
        if (iBots[i] == iCarrier)
            continue;
        MoveBotToSite(iBots[i], iSite, fTarget);
        iAssigned++;
    }

    return iAssigned;
}

// 在候选 bot 列表里找出当前持有 C4 的那个。
// 通过 weapon_c4 实体的 m_hOwnerEntity 反查，而不是读玩家身上的 m_bHasC4（该 sendprop 不存在）。
int FindSquadC4Carrier(int iCount, const int[] iBots)
{
    int iEnt = -1;
    while ((iEnt = FindEntityByClassname(iEnt, "weapon_c4")) != -1)
    {
        int iOwner = GetEntPropEnt(iEnt, Prop_Send, "m_hOwnerEntity");
        if (!IsValidClient(iOwner))
            continue;

        for (int k = 0; k < iCount; k++)
        {
            if (iBots[k] == iOwner)
                return iOwner;
        }
    }
    return 0;
}

void MoveBotToSite(int iBot, int iSite, float fTarget[3])
{
    g_iSquadTarget[iBot] = iSite;
    g_fSquadPos[iBot][0] = fTarget[0];
    g_fSquadPos[iBot][1] = fTarget[1];
    g_fSquadPos[iBot][2] = fTarget[2];
    g_fSquadLastDist[iBot] = 0.0;
    g_iSquadStall[iBot] = 0;

    // 节流间隔必须大于重申间隔，否则每次重申都会绕过节流重新下一次导航指令，
    // bot 的路径状态被反复重置 —— 表现就是在原地徘徊、永远走不到 B 点。
    SmartBotMoveTo(iBot, fTarget, FASTEST_ROUTE, 4.0);

    // 每 4 秒重申一次（原来 1.5 秒），直到进点、判定走不到、或回合结束
    if (g_hSquadTimer[iBot] != null)
    {
        KillTimer(g_hSquadTimer[iBot]);
        g_hSquadTimer[iBot] = null;
    }

    g_hSquadTimer[iBot] = CreateTimer(4.0, Timer_ReassertSquadMove,
                                      GetClientUserId(iBot),
                                      TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_ReassertSquadMove(Handle hTimer, any iUserId)
{
    int iBot = GetClientOfUserId(iUserId);
    if (iBot <= 0 || iBot > MaxClients)
        return Plugin_Stop;

    if (g_iSquadTarget[iBot] == 0 || !IsValidClient(iBot) || !IsFakeClient(iBot) || !IsPlayerAlive(iBot))
    {
        if (iBot >= 1 && iBot <= MaxClients)
        {
            g_hSquadTimer[iBot] = null;
            g_iSquadTarget[iBot] = 0;
        }
        return Plugin_Stop;
    }

    float fPos[3];
    GetClientAbsOrigin(iBot, fPos);
    float fDist = GetVectorDistance(fPos, g_fSquadPos[iBot]);

    if (fDist < 300.0)
    {
        // 已经进点，交还给 bot 自身任务逻辑（下包 / 守点）
        g_hSquadTimer[iBot] = null;
        g_iSquadTarget[iBot] = 0;
        g_iSquadStall[iBot] = 0;
        g_fSquadLastDist[iBot] = 0.0;
        return Plugin_Stop;
    }

    // 停滞检测：连续 5 次（约 20 秒）距离没有缩短 64 单位以上，
    // 说明这个目标点走不到（常见于坐标落在几何体内部或不可达区域），
    // 立刻释放给 bot 自己的 AI，别再让它原地打转。
    if (g_fSquadLastDist[iBot] <= 0.0)
    {
        g_fSquadLastDist[iBot] = fDist;
    }
    else if (g_fSquadLastDist[iBot] - fDist < 64.0)
    {
        if (++g_iSquadStall[iBot] >= 5)
        {
            g_hSquadTimer[iBot] = null;
            g_iSquadTarget[iBot] = 0;
            g_iSquadStall[iBot] = 0;
            g_fSquadLastDist[iBot] = 0.0;
            return Plugin_Stop;
        }
    }
    else
    {
        g_iSquadStall[iBot] = 0;
        g_fSquadLastDist[iBot] = fDist;
    }

    SmartBotMoveTo(iBot, g_fSquadPos[iBot], FASTEST_ROUTE, 4.0);
    return Plugin_Continue;
}

public bool TraceFilter_IgnoreSelf(int iEntity, int iContentsMask, any iData)
{
    if (iEntity == iData)
        return false;

    // 队友 bot 常常挡在玩家正前方，会让标记射线打在 bot 身上导致方向判定偏移
    if (iEntity >= 1 && iEntity <= MaxClients && IsFakeClient(iEntity))
        return false;

    return true;
}

// =====================================================================
// AI 回合战术导演与对枪变招系统
// =====================================================================

bool ParseIntWeights(const char[] szLine, int[] iOut, int iExpectedCount)
{
	char szParts[12][16];
	int iFound = ExplodeString(szLine, " ", szParts, sizeof(szParts), sizeof(szParts[]));
	if (iFound < iExpectedCount)
		return false;

	int iSum = 0;
	for (int i = 0; i < iExpectedCount; i++)
	{
		int v = StringToInt(szParts[i]);
		if (v < 0)
			v = 0;
		iOut[i] = v;
		iSum += v;
	}
	return (iSum > 0);
}

int RollWeightedIndex(const int[] iWeights, int iCount)
{
	int iTotal = 0;
	for (int i = 0; i < iCount; i++)
		iTotal += iWeights[i];
	if (iTotal <= 0)
		return Math_GetRandomInt(0, iCount - 1);

	int iRoll = Math_GetRandomInt(1, iTotal);
	int iAcc = 0;
	for (int i = 0; i < iCount; i++)
	{
		iAcc += iWeights[i];
		if (iRoll <= iAcc)
			return i;
	}
	return iCount - 1;
}

void LoadMapTactics(const char[] szMap)
{
	g_bTacticsMapLoaded = false;
	g_iSiteAIdx = 0;
	g_bHasProPriors = false;
	g_fProExecDelayMin = 14.0;
	g_fProExecDelayMax = 24.0;
	g_szProPriorSource[0] = '\0';
	g_iLoadedVariantTotal = 0;
	for (int i = 0; i < view_as<int>(TP_COUNT); i++)
	{
		g_bHasTacticPt[i] = false;
		g_iTacticVariantCount[i] = 0;
	}

	char szPath[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, szPath, sizeof(szPath), "configs/bot_tactics.cfg");
	if (!FileExists(szPath))
		return;

	KeyValues hKv = new KeyValues("BotTactics");
	if (!hKv.ImportFromFile(szPath) || !hKv.JumpToKey(szMap))
	{
		delete hKv;
		return;
	}

	static const char szKeys[view_as<int>(TP_COUNT)][] = {
		"t_a_main", "t_a_split", "t_mid", "t_b_main", "t_b_split",
		"ct_push_a", "ct_push_mid", "ct_push_b", "ct_flank"
	};

	int iLoaded = 0;
	for (int i = 0; i < view_as<int>(TP_COUNT); i++)
	{
		float fVec[3];
		hKv.GetVector(szKeys[i], fVec, NULL_VECTOR);
		if (!IsTinyVec(fVec))
		{
			Array_Copy(fVec, g_fTacticPts[i], 3);
			Array_Copy(fVec, g_fTacticVariants[i][0], 3);
			g_iTacticVariantCount[i] = 1;
			g_bHasTacticPt[i] = true;
			iLoaded++;
		}
	}

	if (hKv.JumpToKey("pro_priors"))
	{
		char szTF[128], szTL[128], szCTF[96], szCTL[96];
		hKv.GetString("source", g_szProPriorSource, sizeof(g_szProPriorSource), "CounterStrike-25K");
		hKv.GetString("t_weights_full", szTF, sizeof(szTF), "");
		hKv.GetString("t_weights_low", szTL, sizeof(szTL), "");
		hKv.GetString("ct_weights_full", szCTF, sizeof(szCTF), "");
		hKv.GetString("ct_weights_low", szCTL, sizeof(szCTL), "");
		float fMin = hKv.GetFloat("exec_delay_min", 14.0);
		float fMax = hKv.GetFloat("exec_delay_max", 24.0);
		if (fMin >= 8.0 && fMax > fMin && fMax <= 32.0)
		{
			g_fProExecDelayMin = fMin;
			g_fProExecDelayMax = fMax;
		}
		if (ParseIntWeights(szTF, g_iTWeightsFull, 10)
			&& ParseIntWeights(szTL, g_iTWeightsLow, 10)
			&& ParseIntWeights(szCTF, g_iCTWeightsFull, 7)
			&& ParseIntWeights(szCTL, g_iCTWeightsLow, 7))
		{
			g_bHasProPriors = true;
		}
		hKv.GoBack();
	}

	if (hKv.JumpToKey("variants"))
	{
		char szVarKey[48];
		for (int i = 0; i < view_as<int>(TP_COUNT); i++)
		{
			if (!g_bHasTacticPt[i])
				continue;
			for (int v = 1; v < TACTIC_MAX_VARIANTS; v++)
			{
				FormatEx(szVarKey, sizeof(szVarKey), "%s_%d", szKeys[i], v);
				float fVar[3];
				hKv.GetVector(szVarKey, fVar, NULL_VECTOR);
				if (IsTinyVec(fVar))
					continue;
				if (TR_PointOutsideWorld(fVar))
					continue;

				float fGroundZ;
				if (GetGroundHeightNative(fVar, fGroundZ) && FloatAbs(fGroundZ - fVar[2]) <= 64.0)
				{
					fVar[2] = fGroundZ + 4.0;
					int iSlot = g_iTacticVariantCount[i];
					if (iSlot < TACTIC_MAX_VARIANTS)
					{
						Array_Copy(fVar, g_fTacticVariants[i][iSlot], 3);
						g_iTacticVariantCount[i]++;
						g_iLoadedVariantTotal++;
					}
				}
			}
		}
		hKv.GoBack();
	}
	delete hKv;

	g_bTacticsMapLoaded = (iLoaded > 0);

	// 利用 t_a_main 到 g_fSiteA / g_fSiteB 的距离自动校准 A/B 包点标签，防止地图 brush 枚举顺序相反
	if (g_bSitesReady && g_bHasTacticPt[view_as<int>(TP_T_A_MAIN)])
	{
		float fDistA = GetVectorDistance(g_fTacticPts[view_as<int>(TP_T_A_MAIN)], g_fSiteA);
		float fDistB = GetVectorDistance(g_fTacticPts[view_as<int>(TP_T_A_MAIN)], g_fSiteB);
		if (fDistB < fDistA)
			g_iSiteAIdx = 1;
	}

	LogMessage("[bot_tactics] %s 加载 %d/%d 锚点 (+%d 职业站位变体, pro_priors=%d, siteA_idx=%d)",
		szMap, iLoaded, view_as<int>(TP_COUNT), g_iLoadedVariantTotal, g_bHasProPriors ? 1 : 0, g_iSiteAIdx);
}

void GetRealSitePos(int iSite, float fOut[3])
{
	// iSite: 1=A, 2=B
	bool bUseFirst = ((iSite == 1 && g_iSiteAIdx == 0) || (iSite == 2 && g_iSiteAIdx == 1));
	if (bUseFirst)
		Array_Copy(g_fSiteA, fOut, 3);
	else
		Array_Copy(g_fSiteB, fOut, 3);
}

bool GetTacticPointOrSite(TacticPoint ePt, int iFallbackSite, float fOut[3])
{
	int iIdx = view_as<int>(ePt);
	if (g_bHasTacticPt[iIdx])
	{
		int iVarCnt = g_iTacticVariantCount[iIdx];
		if (iVarCnt > 1)
		{
			int iChoice = Math_GetRandomInt(0, iVarCnt - 1);
			Array_Copy(g_fTacticVariants[iIdx][iChoice], fOut, 3);
		}
		else
		{
			Array_Copy(g_fTacticPts[iIdx], fOut, 3);
		}
		return true;
	}
	if (g_bSitesReady)
	{
		GetRealSitePos(iFallbackSite, fOut);
		return true;
	}
	return false;
}

void SetBotTacticPlan(int iBot, BotRole eRole, int iMorale, const float fStage1[3], RouteType eRoute1, const float fStage2[3], RouteType eRoute2, bool bHasStage2 = true)
{
	g_eBotRole[iBot] = eRole;
	g_iBotTacticStage[iBot] = 1;
	g_bBotHasStage2[iBot] = bHasStage2;
	Array_Copy(fStage1, g_fBotStage1Goal[iBot], 3);
	g_eBotStage1Route[iBot] = eRoute1;

	if (bHasStage2)
	{
		Array_Copy(fStage2, g_fBotStage2Goal[iBot], 3);
		g_eBotStage2Route[iBot] = eRoute2;
	}
	else
	{
		Array_Copy(fStage1, g_fBotStage2Goal[iBot], 3);
		g_eBotStage2Route[iBot] = eRoute1;
	}

	g_fTacticLastDist[iBot] = 0.0;
	g_iTacticStall[iBot] = 0;

	SetEntData(iBot, g_iBotMoraleOffset, iMorale);
	if (eRole == ROLE_FAKE_WAIT || eRole == ROLE_LURKER)
		SetDisposition(iBot, OPPORTUNITY_FIRE);
}

void CollectTeamBotsForTactics(int iTeam, int[] iBots, int &iCount)
{
	iCount = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsValidClient(i) && IsFakeClient(i) && IsPlayerAlive(i) && GetClientTeam(i) == iTeam)
			iBots[iCount++] = i;
	}
	// 洗牌打乱顺序，避免每回合固定由同一 slot 担任突破/老六
	for (int i = iCount - 1; i > 0; i--)
	{
		int j = Math_GetRandomInt(0, i);
		int iTmp = iBots[i];
		iBots[i] = iBots[j];
		iBots[j] = iTmp;
	}
}

void GetTPlaybookName(TPlaybook ePlay, char[] szOut, int iMaxLen)
{
	switch (ePlay)
	{
		case TPLAY_RUSH_A:      strcopy(szOut, iMaxLen, "全员提速 Rush A");
		case TPLAY_RUSH_B:      strcopy(szOut, iMaxLen, "全员提速 Rush B");
		case TPLAY_DEFAULT_A:   strcopy(szOut, iMaxLen, "默认控图后集结打 A");
		case TPLAY_DEFAULT_B:   strcopy(szOut, iMaxLen, "默认控图后集结打 B");
		case TPLAY_SPLIT_A:     strcopy(szOut, iMaxLen, "中路夹 A（双线同步）");
		case TPLAY_SPLIT_B:     strcopy(szOut, iMaxLen, "中路夹 B（双线同步）");
		case TPLAY_FAKE_A_TO_B: strcopy(szOut, iMaxLen, "佯攻 A 转真打 B（带包静默等）");
		case TPLAY_FAKE_B_TO_A: strcopy(szOut, iMaxLen, "佯攻 B 转真打 A（带包静默等）");
		case TPLAY_LURK_A:      strcopy(szOut, iMaxLen, "4 人打 A + 1 名老六单摸 B");
		case TPLAY_LURK_B:      strcopy(szOut, iMaxLen, "4 人打 B + 1 名老六单摸 A");
		default:                strcopy(szOut, iMaxLen, "自由默认");
	}
}

void GetCTPlaybookName(CTPlaybook ePlay, char[] szOut, int iMaxLen)
{
	switch (ePlay)
	{
		case CTPLAY_STANDARD:    strcopy(szOut, iMaxLen, "标准防守（2-1-2）");
		case CTPLAY_PUSH_A:      strcopy(szOut, iMaxLen, "开局主动前压抢 A 信息");
		case CTPLAY_PUSH_MID:    strcopy(szOut, iMaxLen, "开局前压中路反清");
		case CTPLAY_PUSH_B:      strcopy(szOut, iMaxLen, "开局主动前压抢 B 信息");
		case CTPLAY_STACK_A:     strcopy(szOut, iMaxLen, "重兵赌 A（4A-1B）");
		case CTPLAY_STACK_B:     strcopy(szOut, iMaxLen, "重兵赌 B（1A-4B）");
		case CTPLAY_MID_CONTEST: strcopy(szOut, iMaxLen, "中路双人强控协同");
		default:                 strcopy(szOut, iMaxLen, "自由防守");
	}
}

TPlaybook PickTPlaybook(int iAvgMoney, int iHalfRound)
{
	bool bLowBuy = (g_iCurrentRound == 0 || g_iCurrentRound == iHalfRound || iAvgMoney < 2500);
	TPlaybook ePick = TPLAY_NONE;

	for (int attempt = 0; attempt < 6; attempt++)
	{
		bool bSiteA = (Math_GetRandomInt(0, 1) == 0);
		if (g_bHasProPriors)
		{
			int iIdx = RollWeightedIndex(bLowBuy ? g_iTWeightsLow : g_iTWeightsFull, 10);
			ePick = view_as<TPlaybook>(iIdx + 1);
		}
		else
		{
			int iRoll = Math_GetRandomInt(1, 100);
			if (bLowBuy)
			{
				if (iRoll <= 50)      ePick = bSiteA ? TPLAY_RUSH_A : TPLAY_RUSH_B;
				else if (iRoll <= 75) ePick = bSiteA ? TPLAY_SPLIT_A : TPLAY_SPLIT_B;
				else if (iRoll <= 90) ePick = bSiteA ? TPLAY_FAKE_A_TO_B : TPLAY_FAKE_B_TO_A;
				else                  ePick = bSiteA ? TPLAY_LURK_A : TPLAY_LURK_B;
			}
			else
			{
				if (iRoll <= 15)      ePick = bSiteA ? TPLAY_RUSH_A : TPLAY_RUSH_B;
				else if (iRoll <= 40) ePick = bSiteA ? TPLAY_DEFAULT_A : TPLAY_DEFAULT_B;
				else if (iRoll <= 65) ePick = bSiteA ? TPLAY_SPLIT_A : TPLAY_SPLIT_B;
				else if (iRoll <= 85) ePick = bSiteA ? TPLAY_FAKE_A_TO_B : TPLAY_FAKE_B_TO_A;
				else                  ePick = bSiteA ? TPLAY_LURK_A : TPLAY_LURK_B;
			}
		}

		// 若当前地图无战术锚点，只保留 Rush 剧本即可正常跑
		if (!g_bTacticsMapLoaded && ePick != TPLAY_RUSH_A && ePick != TPLAY_RUSH_B)
			ePick = bSiteA ? TPLAY_RUSH_A : TPLAY_RUSH_B;

		if (ePick != g_eLastTPlaybook)
			break;
	}
	return ePick;
}

CTPlaybook PickCTPlaybook(int iAvgMoney, int iHalfRound)
{
	bool bLowBuy = (g_iCurrentRound == 0 || g_iCurrentRound == iHalfRound || iAvgMoney < 2800);
	CTPlaybook ePick = CTPLAY_NONE;

	for (int attempt = 0; attempt < 6; attempt++)
	{
		if (g_bHasProPriors)
		{
			int iIdx = RollWeightedIndex(bLowBuy ? g_iCTWeightsLow : g_iCTWeightsFull, 7);
			ePick = view_as<CTPlaybook>(iIdx + 1);
		}
		else
		{
			int iRoll = Math_GetRandomInt(1, 100);
			if (bLowBuy)
			{
				if (iRoll <= 22)      ePick = CTPLAY_STACK_A;
				else if (iRoll <= 45) ePick = CTPLAY_STACK_B;
				else if (iRoll <= 55) ePick = CTPLAY_PUSH_A;
				else if (iRoll <= 65) ePick = CTPLAY_PUSH_MID;
				else if (iRoll <= 75) ePick = CTPLAY_PUSH_B;
				else                  ePick = CTPLAY_STANDARD;
			}
			else
			{
				if (iRoll <= 30)      ePick = CTPLAY_STANDARD;
				else if (iRoll <= 40) ePick = CTPLAY_PUSH_A;
				else if (iRoll <= 50) ePick = CTPLAY_PUSH_MID;
				else if (iRoll <= 60) ePick = CTPLAY_PUSH_B;
				else if (iRoll <= 85) ePick = CTPLAY_MID_CONTEST;
				else if (iRoll <= 92) ePick = CTPLAY_STACK_A;
				else                  ePick = CTPLAY_STACK_B;
			}
		}

		if (!g_bTacticsMapLoaded && (ePick == CTPLAY_PUSH_A || ePick == CTPLAY_PUSH_MID || ePick == CTPLAY_PUSH_B || ePick == CTPLAY_MID_CONTEST))
			ePick = (Math_GetRandomInt(0, 1) == 0) ? CTPLAY_STACK_A : CTPLAY_STACK_B;

		if (ePick != g_eLastCTPlaybook)
			break;
	}
	return ePick;
}

void PlanRoundTactics()
{
	if (!g_bSitesReady)
		return;

	int iHalfRound = g_cvMaxRounds.IntValue / 2;
	float fFreeze = g_cvFreezeTime.FloatValue;

	// ---------- T 方剧本 ----------
	int iTBots[MAXPLAYERS], iTCount = 0;
	CollectTeamBotsForTactics(CS_TEAM_T, iTBots, iTCount);
	g_eTPlaybook = PickTPlaybook(g_iAvgMoneyT, iHalfRound);
	g_eLastTPlaybook = g_eTPlaybook;
	g_bTExecuteTriggered = false;

	float fSiteA[3], fSiteB[3], fMid[3], fAMain[3], fASplit[3], fBMain[3], fBSplit[3];
	GetRealSitePos(1, fSiteA);
	GetRealSitePos(2, fSiteB);
	GetTacticPointOrSite(TP_T_MID, 1, fMid);
	GetTacticPointOrSite(TP_T_A_MAIN, 1, fAMain);
	GetTacticPointOrSite(TP_T_A_SPLIT, 1, fASplit);
	GetTacticPointOrSite(TP_T_B_MAIN, 2, fBMain);
	GetTacticPointOrSite(TP_T_B_SPLIT, 2, fBSplit);

	int iCarrier = FindSquadC4Carrier(iTCount, iTBots);
	// 把 C4 携带者换到下标 0，方便 Fake / Lurk 保证带包者处于安全/主攻位
	if (iCarrier != 0)
	{
		for (int i = 0; i < iTCount; i++)
		{
			if (iTBots[i] == iCarrier)
			{
				iTBots[i] = iTBots[0];
				iTBots[0] = iCarrier;
				break;
			}
		}
	}

	switch (g_eTPlaybook)
	{
		case TPLAY_RUSH_A, TPLAY_RUSH_B:
		{
			bool bToA = (g_eTPlaybook == TPLAY_RUSH_A);
			float fTarget[3];
			Array_Copy(bToA ? fSiteA : fSiteB, fTarget, 3);
			g_fTExecuteTime = g_fRoundStart + fFreeze;
			g_bTExecuteTriggered = true;
			for (int i = 0; i < iTCount; i++)
				SetBotTacticPlan(iTBots[i], ROLE_ENTRY, 2, fTarget, FASTEST_ROUTE, fTarget, FASTEST_ROUTE, false);
		}
		case TPLAY_DEFAULT_A, TPLAY_DEFAULT_B:
		{
			bool bToA = (g_eTPlaybook == TPLAY_DEFAULT_A);
			float fSite[3];
			Array_Copy(bToA ? fSiteA : fSiteB, fSite, 3);
			g_fTExecuteTime = g_fRoundStart + fFreeze + (g_bHasProPriors ? Math_GetRandomFloat(g_fProExecDelayMin, g_fProExecDelayMax) : Math_GetRandomFloat(16.0, 24.0));
			for (int i = 0; i < iTCount; i++)
			{
				float fHold[3];
				if (i == 0)      Array_Copy(bToA ? fAMain : fBMain, fHold, 3);
				else if (i == 1) Array_Copy(fMid, fHold, 3);
				else if (i == 2) Array_Copy(bToA ? fBMain : fAMain, fHold, 3);
				else             Array_Copy(bToA ? fASplit : fBSplit, fHold, 3);
				SetBotTacticPlan(iTBots[i], ROLE_DEFAULT_HOLD, 0, fHold, DEFAULT_ROUTE, fSite, FASTEST_ROUTE, true);
			}
		}
		case TPLAY_SPLIT_A, TPLAY_SPLIT_B:
		{
			bool bToA = (g_eTPlaybook == TPLAY_SPLIT_A);
			float fSite[3];
			Array_Copy(bToA ? fSiteA : fSiteB, fSite, 3);
			float fSplitMin = g_bHasProPriors ? ((g_fProExecDelayMin - 3.0 > 9.0) ? (g_fProExecDelayMin - 3.0) : 9.0) : 12.0;
			float fSplitMax = g_bHasProPriors ? ((g_fProExecDelayMax - 4.0 > fSplitMin + 3.0) ? (g_fProExecDelayMax - 4.0) : (fSplitMin + 3.0)) : 18.0;
			g_fTExecuteTime = g_fRoundStart + fFreeze + Math_GetRandomFloat(fSplitMin, fSplitMax);
			for (int i = 0; i < iTCount; i++)
			{
				if (i < 2)
					SetBotTacticPlan(iTBots[i], ROLE_ENTRY, 1, bToA ? fAMain : fBMain, FASTEST_ROUTE, fSite, FASTEST_ROUTE, true);
				else
					SetBotTacticPlan(iTBots[i], ROLE_SPLIT, 1, bToA ? fASplit : fBSplit, DEFAULT_ROUTE, fSite, FASTEST_ROUTE, true);
			}
		}
		case TPLAY_FAKE_A_TO_B, TPLAY_FAKE_B_TO_A:
		{
			bool bFakeA = (g_eTPlaybook == TPLAY_FAKE_A_TO_B);
			float fRealSite[3], fFakePt[3], fWaitPt[3];
			Array_Copy(bFakeA ? fSiteB : fSiteA, fRealSite, 3);
			Array_Copy(bFakeA ? fAMain : fBMain, fFakePt, 3);
			Array_Copy(bFakeA ? fBMain : fAMain, fWaitPt, 3);
			float fFakeMin = g_bHasProPriors ? ((g_fProExecDelayMin - 1.5 > 10.0) ? (g_fProExecDelayMin - 1.5) : 10.0) : 14.0;
			float fFakeMax = g_bHasProPriors ? ((g_fProExecDelayMax - 2.0 > fFakeMin + 3.0) ? (g_fProExecDelayMax - 2.0) : (fFakeMin + 3.0)) : 20.0;
			g_fTExecuteTime = g_fRoundStart + fFreeze + Math_GetRandomFloat(fFakeMin, fFakeMax);
			for (int i = 0; i < iTCount; i++)
			{
				// 下标 0（带包者优先）一定进静步等待真攻组；最后 2 名做佯攻组
				if (i >= iTCount - 2 && i > 0)
					SetBotTacticPlan(iTBots[i], ROLE_FAKE_DECOY, 1, fFakePt, FASTEST_ROUTE, fRealSite, FASTEST_ROUTE, true);
				else
					SetBotTacticPlan(iTBots[i], ROLE_FAKE_WAIT, 0, fWaitPt, SAFEST_ROUTE, fRealSite, FASTEST_ROUTE, true);
			}
		}
		case TPLAY_LURK_A, TPLAY_LURK_B:
		{
			bool bToA = (g_eTPlaybook == TPLAY_LURK_A);
			float fMainSite[3], fLurkPt[3], fMainPt[3];
			Array_Copy(bToA ? fSiteA : fSiteB, fMainSite, 3);
			Array_Copy(bToA ? fBMain : fAMain, fLurkPt, 3);
			Array_Copy(bToA ? fAMain : fBMain, fMainPt, 3);
			g_fTExecuteTime = g_fRoundStart + fFreeze + Math_GetRandomFloat(10.0, 15.0);
			for (int i = 0; i < iTCount; i++)
			{
				// 最后一个非带包者担任单摸老六
				if (i == iTCount - 1 && i > 0)
					SetBotTacticPlan(iTBots[i], ROLE_LURKER, 0, fLurkPt, SAFEST_ROUTE, fLurkPt, SAFEST_ROUTE, false);
				else
					SetBotTacticPlan(iTBots[i], ROLE_ENTRY, 1, fMainPt, DEFAULT_ROUTE, fMainSite, FASTEST_ROUTE, true);
			}
		}
	}

	// ---------- CT 方剧本 ----------
	int iCTBots[MAXPLAYERS], iCTCount = 0;
	CollectTeamBotsForTactics(CS_TEAM_CT, iCTBots, iCTCount);
	g_eCTPlaybook = PickCTPlaybook(g_iAvgMoneyCT, iHalfRound);
	g_eLastCTPlaybook = g_eCTPlaybook;
	g_fCTPushEndTime = g_fRoundStart + fFreeze + Math_GetRandomFloat(11.0, 16.0);

	float fPushA[3], fPushMid[3], fPushB[3];
	GetTacticPointOrSite(TP_CT_PUSH_A, 1, fPushA);
	GetTacticPointOrSite(TP_CT_PUSH_MID, 1, fPushMid);
	GetTacticPointOrSite(TP_CT_PUSH_B, 2, fPushB);

	switch (g_eCTPlaybook)
	{
		case CTPLAY_STANDARD:
		{
			for (int i = 0; i < iCTCount; i++)
			{
				int iMorale = Math_GetRandomInt(-1, 1);
				float fGoal[3];
				if (i < 2)      Array_Copy(fSiteA, fGoal, 3);
				else if (i < 4) Array_Copy(fSiteB, fGoal, 3);
				else            Array_Copy(fMid, fGoal, 3);
				SetBotTacticPlan(iCTBots[i], ROLE_CT_HOLD, iMorale, fGoal, DEFAULT_ROUTE, fGoal, DEFAULT_ROUTE, false);
			}
		}
		case CTPLAY_PUSH_A, CTPLAY_PUSH_MID, CTPLAY_PUSH_B:
		{
			float fPushPt[3], fBackSite[3];
			if (g_eCTPlaybook == CTPLAY_PUSH_A)
			{
				Array_Copy(fPushA, fPushPt, 3);
				Array_Copy(fSiteA, fBackSite, 3);
			}
			else if (g_eCTPlaybook == CTPLAY_PUSH_B)
			{
				Array_Copy(fPushB, fPushPt, 3);
				Array_Copy(fSiteB, fBackSite, 3);
			}
			else
			{
				Array_Copy(fPushMid, fPushPt, 3);
				Array_Copy(fSiteA, fBackSite, 3);
			}

			for (int i = 0; i < iCTCount; i++)
			{
				if (i < 2)
					SetBotTacticPlan(iCTBots[i], ROLE_CT_PUSHER, 2, fPushPt, FASTEST_ROUTE, fBackSite, SAFEST_ROUTE, true);
				else
				{
					float fHold[3];
					Array_Copy((i % 2 == 0) ? fSiteA : fSiteB, fHold, 3);
					SetBotTacticPlan(iCTBots[i], ROLE_CT_HOLD, 0, fHold, DEFAULT_ROUTE, fHold, DEFAULT_ROUTE, false);
				}
			}
		}
		case CTPLAY_STACK_A, CTPLAY_STACK_B:
		{
			bool bStackA = (g_eCTPlaybook == CTPLAY_STACK_A);
			for (int i = 0; i < iCTCount; i++)
			{
				float fGoal[3];
				// 4 人重兵赌点，1 人单看另一包点
				if (i == 0 && iCTCount >= 2)
					Array_Copy(bStackA ? fSiteB : fSiteA, fGoal, 3);
				else
					Array_Copy(bStackA ? fSiteA : fSiteB, fGoal, 3);
				SetBotTacticPlan(iCTBots[i], ROLE_CT_STACK, 0, fGoal, FASTEST_ROUTE, fGoal, DEFAULT_ROUTE, false);
			}
		}
		case CTPLAY_MID_CONTEST:
		{
			for (int i = 0; i < iCTCount; i++)
			{
				if (i < 2)
					SetBotTacticPlan(iCTBots[i], ROLE_CT_MID, 1, fPushMid, DEFAULT_ROUTE, fSiteA, SAFEST_ROUTE, true);
				else
				{
					float fHold[3];
					Array_Copy((i == 2) ? fSiteA : fSiteB, fHold, 3);
					SetBotTacticPlan(iCTBots[i], ROLE_CT_HOLD, 0, fHold, DEFAULT_ROUTE, fHold, DEFAULT_ROUTE, false);
				}
			}
		}
	}

	// 仅向真人玩家所在阵营播报己方战术，避免剧透敌方变招
	if (g_cvTacticsAnnounce.BoolValue)
	{
		char szTName[64], szCTName[64];
		GetTPlaybookName(g_eTPlaybook, szTName, sizeof(szTName));
		GetCTPlaybookName(g_eCTPlaybook, szCTName, sizeof(szCTName));

		for (int i = 1; i <= MaxClients; i++)
		{
			if (!IsValidClient(i) || IsFakeClient(i))
				continue;
			int iTeam = GetClientTeam(i);
			if (iTeam == CS_TEAM_T)
				PrintToChat(i, "\x04[战术]\x01 本回合己方剧本：\x03%s\x01（按中键可随时接管）", szTName);
			else if (iTeam == CS_TEAM_CT)
				PrintToChat(i, "\x04[战术]\x01 本回合己方剧本：\x03%s\x01（按中键可随时接管）", szCTName);
		}
	}
}

public Action Timer_TacticsUpdate(Handle hTimer, any data)
{
	if (!g_cvEnableTactics.BoolValue || !g_bFreezetimeEnd)
		return Plugin_Continue;

	float fNow = GetGameTime();
	if (!g_bBombPlanted && !g_bTExecuteTriggered && fNow >= g_fTExecuteTime)
		g_bTExecuteTriggered = true;

	for (int i = 1; i <= MaxClients; i++)
	{
		if (g_iBotTacticStage[i] == 0)
			continue;
		if (g_bBombPlanted && g_eBotRole[i] != ROLE_CT_FLANKER)
			continue;
		if (!IsValidClient(i) || !IsFakeClient(i) || !IsPlayerAlive(i))
		{
			g_iBotTacticStage[i] = 0;
			continue;
		}

		// 玩家 sm_mark 接管、定点道具、投掷中、交火中、下包/拆包/避险时绝对让权
		if (g_iSquadTarget[i] != 0 || BotMimic_IsPlayerMimicing(i) || g_iDoingSmokeNum[i] != -1 || g_bThrowGrenade[i])
			continue;
		if (GetEntData(i, g_iBotNearbyEnemiesOffset) > 0 || GetEntData(i, g_iEnemyVisibleOffset) != 0)
			continue;

		TaskType eTask = GetTask(i);
		if (eTask == PLANT_BOMB || eTask == DEFUSE_BOMB || eTask == ESCAPE_FROM_BOMB || eTask == ESCAPE_FROM_FLAMES || eTask == GUARD_LOOSE_BOMB)
			continue;

		int iTeam = GetClientTeam(i);
		float fGoal[3];
		RouteType eRoute;

		if (g_iBotTacticStage[i] == 1)
		{
			Array_Copy(g_fBotStage1Goal[i], fGoal, 3);
			eRoute = g_eBotStage1Route[i];

			float fDist = GetVectorDistance(g_fBotOrigin[i], fGoal);
			bool bAdvanceStage2 = false;

			if (iTeam == CS_TEAM_T && g_bBotHasStage2[i] && g_bTExecuteTriggered && g_eBotRole[i] != ROLE_LURKER)
				bAdvanceStage2 = true;
			else if (iTeam == CS_TEAM_CT && g_bBotHasStage2[i] && (g_eBotRole[i] == ROLE_CT_PUSHER || g_eBotRole[i] == ROLE_CT_MID) && fNow >= g_fCTPushEndTime)
				bAdvanceStage2 = true;
			else if (fDist < 220.0)
			{
				if (!g_bBotHasStage2[i])
				{
					// 单阶段战术已到达最终目标，释放给原生 CCSBot 接管架枪/下包
					g_iBotTacticStage[i] = 0;
					continue;
				}
				else if (g_eBotRole[i] == ROLE_CT_FLANKER)
				{
					bAdvanceStage2 = true;
				}
				else
				{
					// 双阶段战术提前到达集合/等待点：清零停滞计数并原地等待执行信号
					g_iTacticStall[i] = 0;
					g_fTacticLastDist[i] = fDist;
					continue;
				}
			}

			if (bAdvanceStage2)
			{
				g_iBotTacticStage[i] = 2;
				g_fTacticLastDist[i] = 0.0;
				g_iTacticStall[i] = 0;
				if (g_eBotRole[i] == ROLE_FAKE_WAIT || g_eBotRole[i] == ROLE_LURKER)
					SetDisposition(i, ENGAGE_AND_INVESTIGATE);
				Array_Copy(g_fBotStage2Goal[i], fGoal, 3);
				eRoute = g_eBotStage2Route[i];
			}
		}
		else
		{
			Array_Copy(g_fBotStage2Goal[i], fGoal, 3);
			eRoute = g_eBotStage2Route[i];
			if (GetVectorDistance(g_fBotOrigin[i], fGoal) < 260.0)
			{
				g_iBotTacticStage[i] = 0;
				continue;
			}
		}

		// 停滞自释放保护：连续 3 次（~4.5s）距离没缩短 48 码，立刻交还原生 AI
		float fCurDist = GetVectorDistance(g_fBotOrigin[i], fGoal);
		if (g_fTacticLastDist[i] <= 0.0)
		{
			g_fTacticLastDist[i] = fCurDist;
		}
		else if (g_fTacticLastDist[i] - fCurDist < 48.0)
		{
			if (++g_iTacticStall[i] >= 3)
			{
				g_iBotTacticStage[i] = 0;
				continue;
			}
		}
		else
		{
			g_iTacticStall[i] = 0;
			g_fTacticLastDist[i] = fCurDist;
		}

		SmartBotMoveTo(i, fGoal, eRoute, 1.5);
	}

	return Plugin_Continue;
}

public Action Command_TacticsStatus(int iClient, int iArgs)
{
	bool bShowAll = false;
	if (iArgs >= 1)
	{
		char szArg[16];
		GetCmdArg(1, szArg, sizeof(szArg));
		if (StrEqual(szArg, "all", false))
			bShowAll = true;
	}

	char szTName[64], szCTName[64];
	GetTPlaybookName(g_eTPlaybook, szTName, sizeof(szTName));
	GetCTPlaybookName(g_eCTPlaybook, szCTName, sizeof(szCTName));

	int iCallerTeam = (iClient >= 1 && iClient <= MaxClients) ? GetClientTeam(iClient) : 0;
	if (iClient == 0 || bShowAll)
	{
		ReplyToCommand(iClient, "[bot_tactics] enable=%d map_loaded=%d pro_priors=%d(%s) variants=%d exec=%.1f-%.1fs T=[%s] CT=[%s]",
			g_cvEnableTactics.IntValue, g_bTacticsMapLoaded ? 1 : 0, g_bHasProPriors ? 1 : 0,
			g_szProPriorSource[0] ? g_szProPriorSource : "none",
			g_iLoadedVariantTotal, g_fProExecDelayMin, g_fProExecDelayMax, szTName, szCTName);
	}
	else if (iCallerTeam == CS_TEAM_T)
	{
		ReplyToCommand(iClient, "[bot_tactics] 己方 T 剧本: %s", szTName);
	}
	else if (iCallerTeam == CS_TEAM_CT)
	{
		ReplyToCommand(iClient, "[bot_tactics] 己方 CT 剧本: %s", szCTName);
	}

	return Plugin_Handled;
}