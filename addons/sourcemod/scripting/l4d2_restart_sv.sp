#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <regex>
#include <l4d2_restart_sv>

#undef REQUIRE_EXTENSIONS
#include <l4d2_hibernation>
#define REQUIRE_EXTENSIONS

#undef REQUIRE_PLUGIN
#include <left4dhooks>
#include <l4d2_changelevel>
#include <confogl>
#include <steamworks>
#define REQUIRE_PLUGIN

/*****************************************************************
			G L O B A L   V A R S
*****************************************************************/

#define PLUGIN_VERSION "2.13"
#define L4D2_RESTART_SCHEDULED_FORWARD "L4D2Restart_OnServerRestartScheduled"
#define L4D2_RESTART_PREPARE_FORWARD "L4D2Restart_OnPrepare"
#define RESTART_ID_LENGTH 48
#define LOBBY_RELEASE_DELAY 3.0

bool
	g_bChangeMap = false,
	g_bShutdown	 = false,
	g_bRestartCommandIssued = false,
	g_bSkipFirstEmptyRestart = false,
	g_bDisconnectRestartPending,
	g_bReleasingLobbyReservation;

enum struct PluginRuntimeState
{
	bool lateLoad;
	bool hasChangeLevel;
	bool hasLeft4DHooks;
	bool hasHibernation;
}

PluginRuntimeState g_Runtime;

int
	g_iChangeMapTimer		  = 0,
	g_iAcceleratorExtensionId = -1,
	g_iConnectedHumanPlayers  = 0,
	g_iHumanPlayers			  = 0;

ConVar
	g_cvDebug,
	g_cvLog,
	g_cvEnable,
	g_cvDisconnect,
	g_cvTimerChangeMap,
	g_cvConfogl,
	g_cvPluginEnd,
	g_cvDefaultMap,
	g_cvDefaultGameMode,
	g_cvSignal,
	g_cvRestartDelay,
	g_cvRestartMaxWait,
	g_cvUpdate,
	g_cvAccelerator,
	g_cvUnreserve,
	g_cvUnreserveReload,

	g_cvMpGameMode,
	g_cvSvHibernateWhenEmpty,
	g_cvSvHibernatePostgameDelay;

Handle
	g_hChangeMapTimer = null,
	g_hRestartTimer = null,
	g_hAutomaticGrace = null,
	g_hUnreserveTimer = null;

char g_sUnreserveCookie[64];
char g_sUnreserveReloadMap[64];

GlobalForward g_fwdRestartScheduled;
GlobalForward g_fwdRestartPrepare;
GlobalForward g_fwdAutomaticRestartRequested;
ArrayList g_aRestartWaiters;
char g_sRestartId[RESTART_ID_LENGTH];
int g_iRestartBootHigh, g_iRestartBootLow, g_iRestartSequence;
float g_fRestartGraceAt, g_fRestartDeadline;
bool g_bSealingAutomaticRestart;
float g_fAutomaticDeadline, g_fChangeMapGraceEnd;
L4D2RestartReason g_eAutomaticReason;
bool g_bAcceptRestartWaits, g_bRestartUnloadAccelerator, g_bCheckingAutomaticRestart;

char
	g_sDebugLog[PLATFORM_MAX_PATH],
	g_sMapDefault[64],
	g_sGameModeDefault[32];

enum StopSignal
{
	StopSignal_Quit	   = 0,
	StopSignal_Restart = 1,
	StopSignal_Crash   = 2,

	StopSignal_Size	   = 3
};

StopSignal g_ePendingStopSignal = StopSignal_Restart;

char g_sStopSignalNames[StopSignal_Size][] = {
	"quit",
	"_restart",
	"crash"
};

/*****************************************************************
			P L U G I N   I N F O
*****************************************************************/
public Plugin myinfo =
{
	name		= "Restart Server",
	author		= "Lechuga",
	description = "Restart the server when it is without players, after changing the first map or in confogl mode",
	version		= PLUGIN_VERSION,
	url			= "https://github.com/AoC-Gamers/L4D2-Restart-Server"


}

/*****************************************************************
			F O R W A R D   P U B L I C S
*****************************************************************/

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int errorMax)
{
	RegPluginLibrary(L4D2_RESTART_SV_LIBRARY);
	CreateNative("L4D2Restart_RequestWait", OnNativeRequestWait);
	CreateNative("L4D2Restart_ReleaseWait", OnNativeReleaseWait);
	g_Runtime.lateLoad = late;
	return APLRes_Success;
}

public void OnAllPluginsLoaded()
{
	g_Runtime.hasLeft4DHooks = LibraryExists("left4dhooks");
	g_Runtime.hasChangeLevel = LibraryExists("l4d2_changelevel");
	g_Runtime.hasHibernation = LibraryExists(L4D2_HIBERNATION_LIBRARY);
}

public void OnLibraryRemoved(const char[] library)
{
	if (StrEqual(library, "left4dhooks"))
		g_Runtime.hasLeft4DHooks = false;

	if (StrEqual(library, "l4d2_changelevel"))
		g_Runtime.hasChangeLevel = false;

	if (StrEqual(library, L4D2_HIBERNATION_LIBRARY))
	{
		g_Runtime.hasHibernation = false;
		vApplyLegacyHibernationPolicy();
	}
}

public void OnLibraryAdded(const char[] library)
{
	if (StrEqual(library, "left4dhooks"))
		g_Runtime.hasLeft4DHooks = true;

	if (StrEqual(library, "l4d2_changelevel"))
		g_Runtime.hasChangeLevel = true;

	if (StrEqual(library, L4D2_HIBERNATION_LIBRARY))
		g_Runtime.hasHibernation = true;
}

public void OnPluginStart()
{
	g_fwdRestartScheduled = new GlobalForward(
		L4D2_RESTART_SCHEDULED_FORWARD,
		ET_Ignore,
		Param_String,
		Param_Float
	);
	g_fwdRestartPrepare = new GlobalForward(L4D2_RESTART_PREPARE_FORWARD, ET_Ignore,
		Param_String, Param_String, Param_Float);
	g_fwdAutomaticRestartRequested = new GlobalForward(
		"L4D2Restart_OnAutomaticRestartRequested", ET_Event, Param_Cell, Param_String);
	g_aRestartWaiters = new ArrayList();
	g_iRestartBootHigh = GetURandomInt();
	g_iRestartBootLow = GetURandomInt();
	g_bSkipFirstEmptyRestart = true;
	GetCommandLineParam("+map", g_sMapDefault, sizeof(g_sMapDefault));
	GetCommandLineParam("+mp_gamemode", g_sGameModeDefault, sizeof(g_sGameModeDefault));
	BuildPath(Path_SM, g_sDebugLog, sizeof(g_sDebugLog), "logs/restart_sv.log");
	HookEvent("player_team", OnPlayerTeam, EventHookMode_Pre);

	CreateConVar("sm_restartsv_version", PLUGIN_VERSION, "Plugin version", FCVAR_REPLICATED | FCVAR_NOTIFY | FCVAR_SPONLY | FCVAR_DONTRECORD);
	g_cvDebug			= CreateConVar("sm_restartsv_debug", "0", "Debug messages", FCVAR_NONE, true, 0.0, true, 1.0);
	g_cvLog				= CreateConVar("sm_restartsv_log", "1", "Loggin messages", FCVAR_NONE, true, 0.0, true, 1.0);
	g_cvEnable			= CreateConVar("sm_restartsv_enable", "1", "Enable restart handling.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvDisconnect		= CreateConVar("sm_restartsv_disconnect", "1", "Restart when players leave the server", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvTimerChangeMap	= CreateConVar("sm_restartsv_timerchangemap", "60", "Time(sec) to wait before restarting the server after changing the map", FCVAR_NOTIFY, true, 0.0, true, 60.0);
	g_cvConfogl			= CreateConVar("sm_restartsv_confogl", "1", "Restart when confogl has been downloaded and there are no players", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvPluginEnd		= CreateConVar("sm_restartsv_pluginend", "1", "Restart when the plugin ends and there are no players", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvDefaultMap		= CreateConVar("sm_restartsv_defaultmap", "0", "Restart when the current map is not the default", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvDefaultGameMode = CreateConVar("sm_restartsv_defaultgamemode", "0", "Restart when the current gamemode is not the default gamemode from the startup command line", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvSignal			= CreateConVar("sm_restartsv_signal", "1", "The command that should be sent to server to stopped. 0 quit, 1 _restart, 2 crash", FCVAR_NOTIFY, true, 0.0, true, 2.0);
	g_cvRestartDelay	= CreateConVar("sm_restartsv_delay", "5.0", "Grace period in seconds between the restart signal and the stop command", FCVAR_NOTIFY, true, 0.0, true, 30.0);
	g_cvRestartMaxWait	= CreateConVar("sm_restartsv_max_wait", "15.0", "Maximum seconds from the restart signal to wait for consumers", FCVAR_NONE, true, 0.0, true, 60.0);
	g_cvUpdate			= CreateConVar("sm_restartsv_update", "1", "Restart after server receives an update and there are no players", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvAccelerator		= CreateConVar("sm_restartsv_accelerator", "1", "Unload Accelerator extension before restarting the server", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvUnreserve		= CreateConVar("sm_restartsv_unreserve", "1", "Release the lobby reservation after the last human disconnects.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvUnreserveReload = CreateConVar("sm_restartsv_unreserve_reload", "1", "Reload the current map after sm_restartsv_unreserve releases the reservation.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvUnreserve.AddChangeHook(OnUnreserveChanged);

	AutoExecConfig(true, "l4d2_restart_sv");

	AddCommandListener(OnQuitCommand, "quit");
	AddCommandListener(OnQuitCommand, "_restart");
	AddCommandListener(OnQuitCommand, "crash");

	g_cvMpGameMode				 = FindConVar("mp_gamemode");
	g_cvSvHibernateWhenEmpty	 = FindConVar("sv_hibernate_when_empty");
	g_cvSvHibernatePostgameDelay = FindConVar("sv_hibernate_postgame_delay");
	g_Runtime.hasHibernation = LibraryExists(L4D2_HIBERNATION_LIBRARY);
	if (g_cvSvHibernateWhenEmpty != null)
	{
		g_cvSvHibernateWhenEmpty.AddChangeHook(OnHibernateWhenEmptyChanged);
		if (!g_Runtime.hasHibernation)
			vEnsureNoHibernateWhenEmpty();
	}

	RegAdminCmd("sm_restartsv_changing", OnChangingCommand, ADMFLAG_GENERIC);
	RegServerCmd("sm_restartsv_crash", OnCrashCommand);

	if (!g_Runtime.lateLoad)
		return;

	g_Runtime.hasChangeLevel = LibraryExists("l4d2_changelevel");
	g_Runtime.hasLeft4DHooks = LibraryExists("left4dhooks");
	vRefreshPlayerCounts();
	vInitializeMapChangeTimer();
}

public Action OnChangingCommand(int client, int args)
{
	if (!g_cvEnable.BoolValue)
	{
		ReplyToCommand(client, "[Restart SV] Plugin is disabled");
		return Plugin_Handled;
	}

	vRefreshChangeMapTimeRemaining();
	ReplyToCommand(client, "[Restart SV] ChangeMap: %s (Time remaining: %d)", g_bChangeMap ? "true" : "false", g_iChangeMapTimer);
	return Plugin_Handled;
}

public Action OnCrashCommand(int args)
{
	if (g_bShutdown)
		return Plugin_Handled;

	vBeginRestart(true, StopSignal_Crash);
	return Plugin_Handled;
}

public Action OnQuitCommand(int client, const char[] command, int argc)
{
	if (g_bRestartCommandIssued)
		return Plugin_Continue;

	StopSignal signal;
	if (!bResolveStopSignal(command, signal))
		return Plugin_Continue;

	if (!g_cvEnable.BoolValue)
	{
		delete g_hAutomaticGrace;
		if (g_cvAccelerator.BoolValue)
			vUnloadAccelerator();
		g_bShutdown = true;
		g_bRestartCommandIssued = true;
		return Plugin_Continue;
	}

	vBeginRestart(true, signal);
	return Plugin_Handled;
}

public void OnPluginEnd()
{
	vCancelUnreserveTimer();
	vDestroyChangeMapTimer();
	if (g_hAutomaticGrace != null)
	{
		delete g_hAutomaticGrace;
	}
	else if (g_bShutdown && !g_bRestartCommandIssued)
	{
		if (g_aRestartWaiters.Length > 0)
			LogMessage("Restart wait ended by plugin unload (ID:%s)", g_sRestartId);
		vExecuteRestart();
	}
	else if (g_bShutdown)
	{
		vPrintDebug("Shutdown in process (OnPluginEnd)");
	}
	else if (g_cvEnable.BoolValue && g_cvPluginEnd.BoolValue)
	{
		vRefreshPlayerCounts();
		if (!g_iConnectedHumanPlayers)
		{
			vPrintDebug("There are no players (OnPluginEnd)");
			vPrintDebug("OnPluginEnd restart bypass: default-state guard disabled");
			bTryAutomaticRestart(L4D2RestartReason_PluginUnload);
		}
	}

	delete g_hRestartTimer;
	g_hRestartTimer = null;
	delete g_fwdRestartScheduled;
	g_fwdRestartScheduled = null;
	delete g_fwdRestartPrepare;
	delete g_fwdAutomaticRestartRequested;
	delete g_aRestartWaiters;
}

public void OnAutoConfigsBuffered()
{
	vApplyLegacyHibernationPolicy();
}

public void OnHibernateWhenEmptyChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	if (g_Runtime.hasHibernation || !convar.BoolValue)
		return;

	vEnsureNoHibernateWhenEmpty();
}

public Action L4D2_OnHibernationEnter_Pre()
{
	if (g_bShutdown || g_hAutomaticGrace != null || g_bCheckingAutomaticRestart || g_bDisconnectRestartPending
		|| g_hChangeMapTimer != null || g_hUnreserveTimer != null || g_bReleasingLobbyReservation)
		return Plugin_Handled;

	return Plugin_Continue;
}

public void OnMapStart()
{
	vCancelUnreserveTimer();
	bool recoveryReload = false;
	if (g_sUnreserveReloadMap[0] != '\0')
	{
		recoveryReload = bIsCurrentMap(g_sUnreserveReloadMap);
		g_sUnreserveReloadMap[0] = '\0';
	}

	vRefreshPlayerCounts();
	vInitializeMapChangeTimer(recoveryReload);
}

public Action OnChangeMapTimer(Handle timer, any recoveryReload)
{
	if (timer != g_hChangeMapTimer)
		return Plugin_Stop;

	g_bChangeMap = false;
	g_hChangeMapTimer = null;
	g_iChangeMapTimer = 0;
	g_fChangeMapGraceEnd = 0.0;
	vRefreshPlayerCounts();
	if (!g_iConnectedHumanPlayers)
	{
		if (g_bSkipFirstEmptyRestart)
		{
			g_bSkipFirstEmptyRestart = false;
			vPrintDebug("First-start empty timer consumed: restart suppressed to avoid loop");
			return Plugin_Stop;
		}

		if (recoveryReload)
			return Plugin_Stop;

		vPrintDebug("There are no players (OnChangeMapTimer)");
		bTryAutomaticRestart(L4D2RestartReason_EmptyAfterMapChange);
	}
	return Plugin_Stop;
}

public void OnMapEnd()
{
	delete g_hAutomaticGrace;
	vCancelUnreserveTimer();
	vDestroyChangeMapTimer();
	g_bChangeMap = g_cvEnable.BoolValue;
}

/*****************************************************************
			F O R W A R D   P L U G I N
*****************************************************************/
public void LGO_OnMatchModeUnloaded()
{
	if (!g_cvEnable.BoolValue || !g_cvConfogl.BoolValue)
		return;

	if (g_bShutdown)
	{
		vPrintDebug("Shutdown in process (LGO_OnMatchModeUnloaded)");
		return;
	}

	vRefreshPlayerCounts();
	if (g_iConnectedHumanPlayers)
	{
		vPrintDebug("Confogl restart deferred: There are %d players connected (%d in-game)", g_iConnectedHumanPlayers, g_iHumanPlayers);
		return;
	}

	vPrintDebug("Confogl has been unloaded");
	vPrintDebug("Confogl restart bypass: default-state guard disabled");
	bTryAutomaticRestart(L4D2RestartReason_ConfoglUnloaded);
}

public Action SteamWorks_RestartRequested()
{
	if (!g_cvEnable.BoolValue || !g_cvUpdate.BoolValue)
		return Plugin_Continue;

	if (g_bShutdown)
	{
		vPrintDebug("Shutdown in process (SteamWorks_RestartRequested)");
		return Plugin_Continue;
	}

	vRefreshPlayerCounts();
	if (g_iConnectedHumanPlayers)
	{
		vPrintDebug("Update restart deferred: There are %d players connected (%d in-game)", g_iConnectedHumanPlayers, g_iHumanPlayers);
		return Plugin_Continue;
	}

	vPrintDebug("Steam requested a restart");
	// SteamWorks keeps the SDK request true only for a handled result.
	return bTryAutomaticRestart(L4D2RestartReason_SteamRequest) ? Plugin_Handled : Plugin_Continue;
}

/****************************************************************
			C A L L B A C K   F U N C T I O N S
****************************************************************/
public void OnPlayerTeam(Event event, const char[] eventName, bool dontBroadcast)
{
	if (!g_cvEnable.BoolValue || !g_cvDisconnect.BoolValue)
		return;

	if (g_bShutdown)
	{
		vPrintDebug("Shutdown in process (OnPlayerTeam)");
		return;
	}

	if (!event.GetBool("disconnect"))
		return;

	if (view_as<L4DTeam>(event.GetInt("team")) != L4DTeam_Unassigned)
		return;

	int client = GetClientOfUserId(event.GetInt("userid"));
	if (!client || !IsClientInGame(client) || IsFakeClient(client))
		return;

	vRefreshPlayerCounts();

	int	 playersInGame	  = g_iHumanPlayers;
	int	 playersConnected = g_iConnectedHumanPlayers;

	// In EventHookMode_Pre the disconnecting player can still be counted as connected/in-game.
	playersConnected--;
	if (playersConnected < 0)
		playersConnected = 0;

	if (playersInGame > playersConnected)
		playersInGame = playersConnected;

	vPrintDebug("OnPlayerTeam: playersConnected:%d playersInGame:%d", playersConnected, playersInGame);

	if (playersConnected || g_bDisconnectRestartPending)
		return;

	g_bDisconnectRestartPending = true;
	RequestFrame(OnPlayerTeamDisconnectFrame);
}

/*****************************************************************
			P L U G I N   F U N C T I O N S
*****************************************************************/
public bool OnClientConnect(int client, char[] rejectmsg, int maxlen)
{
	if (!g_bSealingAutomaticRestart || g_bRestartCommandIssued || IsFakeClient(client))
		return true;

	strcopy(rejectmsg, maxlen, "Servidor reiniciando. Vuelve a conectar en unos segundos.");
	return false;
}

public void OnClientConnected(int client)
{
	if (!client || client > MaxClients)
		return;

	bool human = !IsFakeClient(client);
	if (human)
	{
		vCancelUnreserveTimer();
		if (g_hAutomaticGrace != null)
		{
			delete g_hAutomaticGrace;
			vPrintDebug("Automatic restart cancelled: human connected during grace");
		}
	}

	if (human && g_bSkipFirstEmptyRestart)
	{
		g_bSkipFirstEmptyRestart = false;
		vPrintDebug("First-start empty timer cleared: human client connected (%N)", client);
	}

	vRefreshPlayerCounts();
}

public void OnClientDisconnect(int client)
{
	if (!g_cvUnreserve.BoolValue || !g_Runtime.hasLeft4DHooks || IsFakeClient(client))
		return;

	vRefreshPlayerCounts(client);
	if (g_iConnectedHumanPlayers || !L4D_LobbyIsReserved())
		return;

	L4D_GetLobbyReservation(g_sUnreserveCookie, sizeof(g_sUnreserveCookie));
	if (g_sUnreserveCookie[0] == '\0')
		return;

	vCancelUnreserveTimer();
	g_hUnreserveTimer = CreateTimer(LOBBY_RELEASE_DELAY, OnUnreserveTimer, _, TIMER_FLAG_NO_MAPCHANGE);
}

public void OnUnreserveChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	if (!convar.BoolValue)
		vCancelUnreserveTimer();
}

void vCancelUnreserveTimer()
{
	if (g_hUnreserveTimer != null && IsValidHandle(g_hUnreserveTimer))
		delete g_hUnreserveTimer;

	g_hUnreserveTimer = null;
}

public Action OnUnreserveTimer(Handle timer)
{
	g_hUnreserveTimer = null;
	vRefreshPlayerCounts();
	if (!g_cvUnreserve.BoolValue || g_iConnectedHumanPlayers)
		return Plugin_Stop;

	// Releasing the reservation can immediately let the engine try to hibernate.
	g_bReleasingLobbyReservation = true;
	bool released = bReleaseLobbyReservation(g_sUnreserveCookie);
	if (released && g_cvUnreserveReload.BoolValue && !g_bShutdown && g_hAutomaticGrace == null)
	{
		char map[64];
		GetCurrentMap(map, sizeof(map));
		vReloadMapAfterUnreserve(map);
	}
	g_bReleasingLobbyReservation = false;

	return Plugin_Stop;
}

public void OnPlayerTeamDisconnectFrame(any data)
{
	g_bDisconnectRestartPending = false;
	if (!g_cvEnable.BoolValue || !g_cvDisconnect.BoolValue)
		return;

	if (g_bShutdown)
	{
		vPrintDebug("Shutdown in process (OnPlayerTeamDisconnectFrame)");
		return;
	}

	vRefreshPlayerCounts();
	if (g_iConnectedHumanPlayers)
		return;

	vPrintDebug("There are no players (OnPlayerTeamDisconnectFrame)");
	bTryAutomaticRestart(L4D2RestartReason_LastHumanDisconnected);
}

void vRefreshPlayerCounts(int excludedClient = 0)
{
	g_iConnectedHumanPlayers = 0;
	g_iHumanPlayers			 = 0;

	for (int client = 1; client <= MaxClients; client++)
	{
		if (client == excludedClient || !IsClientConnected(client) || IsFakeClient(client))
			continue;

		g_iConnectedHumanPlayers++;

		if (!IsClientInGame(client))
			continue;

		if (view_as<L4DTeam>(GetClientTeam(client)) == L4DTeam_Unassigned)
			continue;

		g_iHumanPlayers++;
	}
}

/**
 * Checks eligibility, then asks subscribers before starting an automatic restart.
 *
 * @param reason Trigger for the automatic restart.
 * @return       True if this attempt started a restart.
 */
bool bTryAutomaticRestart(L4D2RestartReason reason)
{
	if (g_bShutdown || g_hAutomaticGrace != null || g_bCheckingAutomaticRestart || !g_cvEnable.BoolValue)
		return false;

	StopSignal signal = view_as<StopSignal>(g_cvSignal.IntValue);
	if (!bAllowsAutomaticRestart(reason, signal))
		return false;

	g_eAutomaticReason = reason;
	return bScheduleEmptyRestart(signal, reason != L4D2RestartReason_PluginUnload);
}

bool bAllowsAutomaticRestart(L4D2RestartReason reason, StopSignal signal)
{
	vRefreshPlayerCounts();
	if (g_iConnectedHumanPlayers)
	{
		vPrintDebug("Restarting aborted: There are %d players connected (%d in-game)", g_iConnectedHumanPlayers, g_iHumanPlayers);
		return false;
	}

	bool defaultMapGuardEnabled	  = g_cvDefaultMap.BoolValue;
	bool defaultGameModeGuardEnabled = g_cvDefaultGameMode.BoolValue;
	bool defaultStateGuardEnabled	  = defaultMapGuardEnabled || defaultGameModeGuardEnabled;
	bool isDefaultMap			  = bIsDefaultMap();
	bool isDefaultGameMode		  = bIsDefaultGameMode();
	bool matchesDefaultMap		  = !defaultMapGuardEnabled || isDefaultMap;
	bool matchesDefaultGameMode = !defaultGameModeGuardEnabled || isDefaultGameMode;
	bool bypassDefaultState = reason == L4D2RestartReason_ConfoglUnloaded
		|| reason == L4D2RestartReason_PluginUnload;

	if (!bypassDefaultState && defaultStateGuardEnabled && matchesDefaultMap && matchesDefaultGameMode)
	{
		vPrintDebug("Restarting aborted: Server is in default state (map:%s gamemode:%s)", isDefaultMap ? "default" : "custom", isDefaultGameMode ? "default" : "custom");
		return false;
	}

	if (g_bChangeMap)
	{
		vRefreshChangeMapTimeRemaining();
		vPrintDebug("Restarting aborted: Map is changing (%d sec remain)", g_iChangeMapTimer);
		return false;
	}

	Action result = Plugin_Continue;
	g_bCheckingAutomaticRestart = true;
	Call_StartForward(g_fwdAutomaticRestartRequested);
	Call_PushCell(reason);
	Call_PushString(g_sStopSignalNames[signal]);
	Call_Finish(result);
	g_bCheckingAutomaticRestart = false;

	if (result >= Plugin_Handled)
	{
		vPrintDebug("Automatic restart rejected (Reason:%d Signal:%s)", reason, g_sStopSignalNames[signal]);
		return false;
	}

	return !g_bShutdown;
}

void vWakeForRestart()
{
	if (!g_Runtime.hasHibernation)
		vApplyLegacyHibernationPolicy();
	else if (L4D2_Hibernation_IsHibernating())
		vEnsureNoHibernateWhenEmpty();
}

bool bScheduleEmptyRestart(StopSignal signal, bool allowDelay)
{
	float grace = allowDelay ? g_cvRestartDelay.FloatValue : 0.0;
	g_fAutomaticDeadline = GetEngineTime() + (allowDelay ? g_cvRestartMaxWait.FloatValue : 0.0);
	if (grace <= 0.0)
		return bCommitEmptyRestart(signal);

	// While this timer exists, subscribers have not started sealing their data.
	vWakeForRestart();
	g_hAutomaticGrace = CreateTimer(grace, OnAutomaticGraceElapsed, signal);
	if (g_hAutomaticGrace == null)
		LogError("Could not schedule empty-server grace; automatic restart cancelled");
	return g_hAutomaticGrace != null;
}

Action OnAutomaticGraceElapsed(Handle timer, StopSignal signal)
{
	if (timer == g_hAutomaticGrace)
	{
		g_hAutomaticGrace = null;
		if (g_cvEnable.BoolValue && !g_bShutdown && bAllowsAutomaticRestart(g_eAutomaticReason, signal))
			bCommitEmptyRestart(signal);
	}
	return Plugin_Stop;
}

bool bCommitEmptyRestart(StopSignal signal)
{
	vRefreshPlayerCounts();
	if (!g_cvEnable.BoolValue || g_bShutdown || g_bChangeMap || g_iConnectedHumanPlayers)
		return false;

	g_bSealingAutomaticRestart = true;
	vBeginRestart(true, signal);
	return true;
}

bool bReleaseLobbyReservation(const char[] expectedCookie)
{
	if (!g_Runtime.hasLeft4DHooks || !L4D_LobbyIsReserved())
		return false;

	char reservation[64];
	L4D_GetLobbyReservation(reservation, sizeof(reservation));
	if (!StrEqual(expectedCookie, reservation))
		return false;

	L4D_LobbyUnreserve();
	if (L4D_LobbyIsReserved())
		return false;

	vPrintDebug("Lobby reservation released");
	return true;
}

void vReloadMapAfterUnreserve(const char[] map)
{
	if (map[0] == '\0')
		return;

	strcopy(g_sUnreserveReloadMap, sizeof(g_sUnreserveReloadMap), map);
	vPrintDebug("Reloading map after releasing lobby reservation: %s", map);
	if (g_Runtime.hasChangeLevel)
		L4D2_ChangeLevel(map);
	else
		ForceChangeLevel(map, "Lobby reservation released");
}

/**
 * Resets and recreates the post-map-change timer.
 *
 * This helper is used both on normal map start and during late load so the plugin keeps
 * the same timing behavior regardless of when it was loaded.
 */
void vInitializeMapChangeTimer(bool recoveryReload = false)
{
	vDestroyChangeMapTimer();
	g_iChangeMapTimer	 = 0;
	g_fChangeMapGraceEnd = 0.0;

	if (!g_cvEnable.BoolValue)
	{
		g_bChangeMap = false;
		return;
	}

	g_iChangeMapTimer	 = g_cvTimerChangeMap.IntValue;
	g_fChangeMapGraceEnd = GetTickedTime() + float(g_iChangeMapTimer);
	g_hChangeMapTimer	 = CreateTimer(float(g_iChangeMapTimer), OnChangeMapTimer, recoveryReload, TIMER_FLAG_NO_MAPCHANGE);
}

void vDestroyChangeMapTimer()
{
	if (g_hChangeMapTimer == null)
		return;

	if (IsValidHandle(g_hChangeMapTimer))
		delete g_hChangeMapTimer;

	g_hChangeMapTimer = null;
}

void vRefreshChangeMapTimeRemaining()
{
	if (!g_bChangeMap || g_fChangeMapGraceEnd <= 0.0)
	{
		g_iChangeMapTimer = 0;
		return;
	}

	int secondsRemaining = RoundToCeil(g_fChangeMapGraceEnd - GetTickedTime());
	g_iChangeMapTimer	 = (secondsRemaining > 0) ? secondsRemaining : 0;
}

/**
 * Starts the final restart sequence.
 *
 * This helper centralizes one-time shutdown preparation, optionally unloading Accelerator
 * before delegating to the low-level restart command.
 *
 * @param unloadAccelerator Whether Accelerator should be unloaded before restarting.
 * @param signal            Server console command selected for this restart.
 */
void vBeginRestart(
	bool unloadAccelerator,
	StopSignal signal
)
{
	if (g_bShutdown)
		return;

	delete g_hAutomaticGrace;
	g_bShutdown = true;
	// A console restart can begin after the server has already fallen asleep.
	vWakeForRestart();
	g_ePendingStopSignal = signal;

	float now = GetEngineTime();
	float delay = g_bSealingAutomaticRestart ? 0.0 : g_cvRestartDelay.FloatValue;
	float maxWait = g_bSealingAutomaticRestart ? g_fAutomaticDeadline - now : g_cvRestartMaxWait.FloatValue;
	if (maxWait < delay)
		maxWait = delay;

	g_fRestartGraceAt = now + delay;
	g_fRestartDeadline = now + maxWait;
	g_bRestartUnloadAccelerator = unloadAccelerator;
	FormatEx(g_sRestartId, sizeof(g_sRestartId), "%d-%08x%08x-%d",
		GetTime(), g_iRestartBootHigh, g_iRestartBootLow, ++g_iRestartSequence);
	g_bAcceptRestartWaits = maxWait > 0.0;
	Call_StartForward(g_fwdRestartPrepare);
	Call_PushString(g_sRestartId);
	Call_PushString(g_sStopSignalNames[g_ePendingStopSignal]);
	Call_PushFloat(maxWait);
	Call_Finish();
	g_bAcceptRestartWaits = false;
	vNotifyRestartScheduled(g_ePendingStopSignal, delay);
	vAdvanceRestart();
}

public Action OnRestartTimer(Handle timer)
{
	if (timer != g_hRestartTimer)
		return Plugin_Stop;
	g_hRestartTimer = null;
	vAdvanceRestart();
	return Plugin_Stop;
}

public any OnNativeRequestWait(Handle plugin, int params)
{
	if (params != 1 || !g_bAcceptRestartWaits)
		return false;
	char id[RESTART_ID_LENGTH + 1];
	GetNativeString(1, id, sizeof(id));
	if (!StrEqual(id, g_sRestartId))
		return false;
	if (g_aRestartWaiters.FindValue(plugin) == -1)
		g_aRestartWaiters.Push(plugin);
	return true;
}

public any OnNativeReleaseWait(Handle plugin, int params)
{
	if (params != 1 || !g_bShutdown || g_bRestartCommandIssued)
		return false;
	char id[RESTART_ID_LENGTH + 1];
	GetNativeString(1, id, sizeof(id));
	if (!StrEqual(id, g_sRestartId))
		return false;
	int index = g_aRestartWaiters.FindValue(plugin);
	if (index == -1)
		return false;
	g_aRestartWaiters.Erase(index);
	if (!g_bAcceptRestartWaits && g_aRestartWaiters.Length == 0)
		RequestFrame(OnRestartWaitReleased);
	return true;
}

public void OnRestartWaitReleased(any ignored)
{
	if (g_bRestartCommandIssued)
		return;
	delete g_hRestartTimer;
	vAdvanceRestart();
}

void vAdvanceRestart()
{
	if (g_bRestartCommandIssued)
		return;

	float now = GetEngineTime();
	bool waiting = g_aRestartWaiters.Length > 0;
	float next = waiting ? g_fRestartDeadline : g_fRestartGraceAt;
	if (next > now)
	{
		g_hRestartTimer = CreateTimer(next - now, OnRestartTimer);
		if (g_hRestartTimer != null)
			return;
		LogError("Restart timer creation failed (ID:%s)", g_sRestartId);
	}
	else if (waiting)
		LogMessage("Restart wait expired (ID:%s Pending:%d)", g_sRestartId, g_aRestartWaiters.Length);
	vExecuteRestart(g_bRestartUnloadAccelerator);
}

void vNotifyRestartScheduled(StopSignal signal, float delay)
{
	vPrintDebug("Restart scheduled (Signal:%s Delay:%.1f)", g_sStopSignalNames[signal], delay);
	if (g_cvLog.BoolValue)
		LogMessage("Restart scheduled (Signal:%s Delay:%.1f ID:%s)", g_sStopSignalNames[signal], delay, g_sRestartId);
	if (g_fwdRestartScheduled == null)
		return;

	Call_StartForward(g_fwdRestartScheduled);
	Call_PushString(g_sStopSignalNames[signal]);
	Call_PushFloat(delay);
	Call_Finish();
}

void vExecuteRestart(bool unloadAccelerator = true)
{
	if (g_bRestartCommandIssued)
		return;
	if (unloadAccelerator && g_cvAccelerator.BoolValue)
		vUnloadAccelerator();
	g_bRestartCommandIssued = true;
	RestartServer();
}

void vApplyLegacyHibernationPolicy()
{
	if (g_Runtime.hasHibernation)
		return;

	vEnsureNoHibernateWhenEmpty();

	if (g_cvSvHibernatePostgameDelay != null && g_cvSvHibernatePostgameDelay.IntValue != 1000)
	{
		g_cvSvHibernatePostgameDelay.SetInt(1000);
		vPrintDebug("Controlled restart: sv_hibernate_postgame_delay forced to 1000");
	}
}

void vEnsureNoHibernateWhenEmpty()
{
	if (g_cvSvHibernateWhenEmpty != null && g_cvSvHibernateWhenEmpty.BoolValue)
	{
		g_cvSvHibernateWhenEmpty.SetBool(false);
		vPrintDebug("sv_hibernate_when_empty forced to 0");
	}
}

/**
 * Checks if the current map is the default map.
 *
 * @return True if the current map is the default map, false otherwise.
 */
bool bIsDefaultMap()
{
	return bIsCurrentMap(g_sMapDefault);
}

bool bIsCurrentMap(const char[] map)
{
	char currentMap[64];
	GetCurrentMap(currentMap, sizeof(currentMap));

	return StrEqual(map, currentMap, false);
}

/**
 * Checks if the current gamemode matches the startup default gamemode.
 *
 * @return True if the current gamemode matches the startup default, false otherwise.
 */
bool bIsDefaultGameMode()
{
	if (g_sGameModeDefault[0] == '\0' || g_cvMpGameMode == null)
		return true;

	char currentGameMode[32];
	g_cvMpGameMode.GetString(currentGameMode, sizeof(currentGameMode));
	return StrEqual(g_sGameModeDefault, currentGameMode, false);
}

/**
 * Restarts the server.
 *
 * The exact command depends on the configured stop signal.
 */
void RestartServer()
{
	StopSignal signal = g_ePendingStopSignal;
	if (signal == StopSignal_Crash)
		SetCommandFlags("crash", GetCommandFlags("crash") & ~FCVAR_CHEAT);

	vPrintDebug("Restarting server (Signal:%s)", g_sStopSignalNames[signal]);
	if (g_cvLog.BoolValue)
		LogMessage("Restarting server (Signal:%s ID:%s)", g_sStopSignalNames[signal], g_sRestartId);
	ServerCommand(g_sStopSignalNames[signal]);
	ServerExecute();
}

bool bResolveStopSignal(const char[] command, StopSignal &signal)
{
	for (int i = 0; i < view_as<int>(StopSignal_Size); i++)
	{
		if (!StrEqual(command, g_sStopSignalNames[i], false))
			continue;
		signal = view_as<StopSignal>(i);
		return true;
	}
	return false;
}

/**
 * Prints a debug message to the server console.
 *
 * @param message The message to be printed.
 * @param ... Additional arguments to be formatted into the message.
 */
void vPrintDebug(const char[] message, any...)
{
	if (!g_cvDebug.BoolValue)
		return;

	static char formattedMessage[512];
	VFormat(formattedMessage, sizeof(formattedMessage), message, 2);

	PrintToServer("[Restart SV] %s", formattedMessage);
	LogToFileEx(g_sDebugLog, "%s", formattedMessage);
}

/**
 * Unloads the Accelerator extension if it is currently present.
 */
void vUnloadAccelerator()
{
	int acceleratorExtensionId;
	if ((acceleratorExtensionId = iGetAcceleratorExtNumberFromCmd()) == 0)
		return;

	ServerCommand("sm exts unload %i 0", acceleratorExtensionId);
	ServerExecute();
	g_iAcceleratorExtensionId = -1;
}

/**
 * Resolves the extension slot number used by Accelerator in `sm exts list`.
 *
 * @return The Accelerator extension id, or 0 when it is not found.
 */
int iGetAcceleratorExtNumberFromCmd()	 // @Forgetest
{
	if (g_iAcceleratorExtensionId > 0)
		return g_iAcceleratorExtensionId;

	int	 extensionId = 0;
	char responseBuffer[4096];
	// fetch a list of sourcemod extensions
	ServerCommandEx(responseBuffer, sizeof(responseBuffer), "sm exts list");
	// matching ext name only should suffice
	Regex regex = new Regex("\\[([0-9]+)\\] Accelerator");
	// actually matched?
	if (regex.Match(responseBuffer) > 0 && regex.CaptureCount() == 2)
	{
		char extensionBuffer[4] = "0";
		// 0 is the full string "[?] Accelerator"
		// 1 is the matched extension number
		if (regex.GetSubString(1, extensionBuffer, sizeof(extensionBuffer)))
		{
			if (extensionBuffer[0] != 0 && IsCharNumeric(extensionBuffer[0]))
				extensionId = StringToInt(extensionBuffer, 10);
		}
	}
	delete regex;
	g_iAcceleratorExtensionId = extensionId;
	return extensionId;
}
