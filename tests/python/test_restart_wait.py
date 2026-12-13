"""Exercise production restart decisions and waits with SourceMod adapters."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
SCRIPTING = ROOT / "addons/sourcemod/scripting"


def body(source, name):
    signature = re.search(r"(?:public )?(?:any|bool|void|Action) " + name + r"\([^)]*\)\s*\{", source)
    if signature is None:
        raise AssertionError(f"No production function {name}")
    depth = 1
    for end in range(signature.end(), len(source)):
        depth += (source[end] == "{") - (source[end] == "}")
        if not depth:
            return source[signature.start():end + 1]
    raise AssertionError(f"No complete body for {name}")


class RestartWait(unittest.TestCase):
    def run_adapter(self, source):
        compiler = shutil.which("c++") or shutil.which("g++") or shutil.which("clang++")
        if compiler is None:
            self.fail("C++ compiler unavailable for the SourceMod adapter")
        with tempfile.TemporaryDirectory(prefix="restart-wait-") as directory:
            cpp = Path(directory) / "restart.cpp"
            binary = Path(directory) / ("restart.exe" if os.name == "nt" else "restart")
            cpp.write_text(source)
            subprocess.run([compiler, "-std=c++17", "-Wall", "-Wextra", "-Werror",
                            "-Wno-unused-parameter", str(cpp), "-o", str(binary)], check=True)
            subprocess.run([str(binary)], check=True)

    def test_automatic_restart_veto(self):
        source = (SCRIPTING / "l4d2_restart_sv.sp").read_text()
        include = (SCRIPTING / "include/l4d2_restart_sv.inc").read_text()
        reason = re.search(r"enum L4D2RestartReason\s*\{[^}]+\}", include).group()
        functions = "\n".join(body(source, name) for name in (
            "bAllowsAutomaticRestart", "bTryAutomaticRestart", "SteamWorks_RestartRequested", "OnQuitCommand",
            "bScheduleEmptyRestart", "OnAutomaticGraceElapsed", "bCommitEmptyRestart", "OnClientConnect",
        )).replace("public ", "").replace("view_as<", "static_cast<").replace("const char[]", "const char*")
        functions = (functions.replace("delete g_hAutomaticGrace;", "g_hAutomaticGrace = 0;")
                     .replace("char[] rejectmsg", "char* rejectmsg").replace("null", "0"))
        harness = r'''
#include <cassert>
#include <cstring>
enum Action { Plugin_Continue, Plugin_Changed, Plugin_Handled = 3, Plugin_Stop };
enum StopSignal { StopSignal_Quit, StopSignal_Restart, StopSignal_Crash };
const char* g_sStopSignalNames[] = {"quit", "_restart", "crash"};
struct ConVar { bool BoolValue; int IntValue; };
struct Seconds { float FloatValue; } g_cvRestartDelay{5}, g_cvRestartMaxWait{15};
ConVar g_cvEnable{true, 0}, g_cvUpdate{true, 0}, g_cvSignal{false, StopSignal_Restart};
ConVar g_cvDefaultMap{}, g_cvDefaultGameMode{}, g_cvAccelerator{};
bool g_bShutdown, g_bCheckingAutomaticRestart, g_bChangeMap, g_bRestartCommandIssued;
int g_iConnectedHumanPlayers, g_iHumanPlayers, g_iChangeMapTimer;
int g_fwdAutomaticRestartRequested, consultations, preparations;
L4D2RestartReason seenReason, g_eAutomaticReason;
const char* seenSignal;
Action listener = Plugin_Continue;
bool reenter, g_bSealingAutomaticRestart, timerFails;
using Handle = int;
Handle g_hAutomaticGrace;
float now, g_fAutomaticDeadline;
float GetEngineTime() { return now; }
void vWakeForRestart() {}
void LogError(const char*, ...) {}
bool IsFakeClient(int client) { return client == 9; }
void strcopy(char* out, int len, const char* value) { std::strncpy(out, value, len); }
bool bScheduleEmptyRestart(StopSignal, bool);
bool bCommitEmptyRestart(StopSignal);
Action OnAutomaticGraceElapsed(Handle, StopSignal);
Handle CreateTimer(float seconds, Action (*)(Handle, StopSignal), StopSignal signal) {
    assert(seconds == 5 && signal == StopSignal_Restart);
    return timerFails ? 0 : 12;
}
bool bTryAutomaticRestart(L4D2RestartReason reason);
void vRefreshPlayerCounts() {}
void vRefreshChangeMapTimeRemaining() {}
bool bIsDefaultMap() { return false; }
bool bIsDefaultGameMode() { return false; }
void vPrintDebug(const char*, ...) {}
void vUnloadAccelerator() {}
void Call_StartForward(int) { assert(g_bCheckingAutomaticRestart && !g_bShutdown); ++consultations; }
void Call_PushCell(L4D2RestartReason reason) { seenReason = reason; }
void Call_PushString(const char* stop) { seenSignal = stop; }
void Call_Finish(Action& result) {
    if (reenter)
        assert(!bTryAutomaticRestart(L4D2RestartReason_ConfoglUnloaded));
    result = listener;
}
bool bResolveStopSignal(const char* command, StopSignal& stop) {
    for (int index = StopSignal_Quit; index <= StopSignal_Crash; ++index) {
        if (std::strcmp(command, g_sStopSignalNames[index]) == 0) {
            stop = static_cast<StopSignal>(index);
            return true;
        }
    }
    return false;
}
void vBeginRestart(bool, StopSignal stop) {
    assert(!g_bCheckingAutomaticRestart && !g_bShutdown);
    assert(stop == StopSignal_Restart);
    g_hAutomaticGrace = 0;
    g_bShutdown = true;
    ++preparations;
}
'''
        cases = r'''
int main() {
    g_iConnectedHumanPlayers = 1;
    assert(!bTryAutomaticRestart(L4D2RestartReason_LastHumanDisconnected) && consultations == 0);
    g_iConnectedHumanPlayers = 0;
    listener = Plugin_Handled;
    reenter = true;
    assert(SteamWorks_RestartRequested() == Plugin_Continue);
    assert(consultations == 1 && preparations == 0 && !g_bShutdown && !g_bCheckingAutomaticRestart);
    assert(seenReason == L4D2RestartReason_SteamRequest && std::strcmp(seenSignal, "_restart") == 0);

    listener = Plugin_Continue;
    assert(SteamWorks_RestartRequested() == Plugin_Handled);
    assert(consultations == 2 && preparations == 0 && g_hAutomaticGrace && !g_bShutdown);
    char reason[128] = {};
    assert(OnClientConnect(1, reason, sizeof(reason)));
    g_iConnectedHumanPlayers = 1;
    OnAutomaticGraceElapsed(g_hAutomaticGrace, StopSignal_Restart);
    assert(!g_hAutomaticGrace && !g_bSealingAutomaticRestart && preparations == 0);
    g_iConnectedHumanPlayers = 0;
    assert(SteamWorks_RestartRequested() == Plugin_Handled && g_fAutomaticDeadline == 15);
    OnAutomaticGraceElapsed(11, StopSignal_Restart);
    assert(g_hAutomaticGrace && preparations == 0);
    now = 5;
    OnAutomaticGraceElapsed(g_hAutomaticGrace, StopSignal_Restart);
    assert(g_bSealingAutomaticRestart && g_bShutdown && preparations == 1);
    assert(!OnClientConnect(1, reason, sizeof(reason)) && reason[0]);
    assert(OnClientConnect(9, reason, sizeof(reason)));
    g_bSealingAutomaticRestart = false;

    g_bShutdown = false;
    listener = Plugin_Stop;
    assert(!bTryAutomaticRestart(L4D2RestartReason_PluginUnload));
    assert(consultations == 5 && preparations == 1 && !g_bShutdown);
    assert(OnQuitCommand(0, "_restart", 0) == Plugin_Handled);
    assert(consultations == 5 && preparations == 2 && g_bShutdown && !g_bSealingAutomaticRestart);

    g_bShutdown = false;
    listener = Plugin_Changed;
    assert(bTryAutomaticRestart(L4D2RestartReason_PluginUnload));
    assert(consultations == 6 && preparations == 3 && g_bShutdown && g_bSealingAutomaticRestart && g_fAutomaticDeadline == now);

    g_bShutdown = g_bSealingAutomaticRestart = false;
    assert(bTryAutomaticRestart(L4D2RestartReason_LastHumanDisconnected));
    listener = Plugin_Handled;
    OnAutomaticGraceElapsed(g_hAutomaticGrace, StopSignal_Restart);
    assert(seenReason == L4D2RestartReason_LastHumanDisconnected && consultations == 8);
    assert(!g_bShutdown && !g_bSealingAutomaticRestart && preparations == 3);

    listener = Plugin_Continue;
    assert(bTryAutomaticRestart(L4D2RestartReason_EmptyAfterMapChange));
    g_bChangeMap = true;
    OnAutomaticGraceElapsed(g_hAutomaticGrace, StopSignal_Restart);
    assert(!g_bShutdown && !g_bSealingAutomaticRestart && preparations == 3);
    g_bChangeMap = false;

    timerFails = true;
    assert(!bTryAutomaticRestart(L4D2RestartReason_LastHumanDisconnected));
    assert(!g_hAutomaticGrace && !g_bSealingAutomaticRestart && preparations == 3);
    g_cvEnable.BoolValue = false;
    assert(OnQuitCommand(0, "quit", 0) == Plugin_Continue);
    assert(g_bShutdown && g_bRestartCommandIssued && preparations == 3);
}
'''
        self.run_adapter(reason + ";\n" + harness + functions + cases)

    def test_hibernation_policy_handoff(self):
        source = (SCRIPTING / "l4d2_restart_sv.sp").read_text()
        functions = "\n".join(body(source, name) for name in (
            "OnAllPluginsLoaded", "OnLibraryAdded", "OnLibraryRemoved",
            "OnAutoConfigsBuffered", "OnHibernateWhenEmptyChanged", "L4D2_OnHibernationEnter_Pre",
            "vApplyLegacyHibernationPolicy", "vEnsureNoHibernateWhenEmpty",
        )).replace("public ", "").replace("const char[]", "const char*")
        functions = re.sub(r"\bnull\b", "0", functions)
        functions = re.sub(r"(g_cvSvHibernate\w+)\.", r"\1->", functions)
        harness = r'''
#include <cassert>
#include <cstring>
#include <initializer_list>
enum Action { Plugin_Continue, Plugin_Handled };
struct {
    bool hasLeft4DHooks, hasChangeLevel, hasHibernation;
} g_Runtime;
constexpr char L4D2_HIBERNATION_LIBRARY[] = "l4d2_hibernation";
struct ConVar {
    bool BoolValue;
    int IntValue;
    void SetBool(bool value) { BoolValue = value; }
    void SetInt(int value) { IntValue = value; }
} whenEmpty{true, 0}, postgameDelay{false, 5};
ConVar* g_cvSvHibernateWhenEmpty = &whenEmpty;
ConVar* g_cvSvHibernatePostgameDelay = &postgameDelay;
bool g_bShutdown, g_bCheckingAutomaticRestart, g_bDisconnectRestartPending, g_bReleasingLobbyReservation;
int g_hChangeMapTimer, g_hUnreserveTimer, g_hAutomaticGrace;
bool extensionLoaded;
bool StrEqual(const char* a, const char* b) { return std::strcmp(a, b) == 0; }
bool LibraryExists(const char* name) { return extensionLoaded && StrEqual(name, L4D2_HIBERNATION_LIBRARY); }
void vPrintDebug(const char*, ...) {}
void vApplyLegacyHibernationPolicy();
void vEnsureNoHibernateWhenEmpty();
'''
        cases = r'''
int main() {
    extensionLoaded = true;
    OnAllPluginsLoaded();
    OnAutoConfigsBuffered();
    OnHibernateWhenEmptyChanged(whenEmpty, "0", "1");
    assert(g_Runtime.hasHibernation && whenEmpty.BoolValue && postgameDelay.IntValue == 5);
    assert(L4D2_OnHibernationEnter_Pre() == Plugin_Continue);
    for (bool* work : {&g_bShutdown, &g_bCheckingAutomaticRestart,
                       &g_bDisconnectRestartPending, &g_bReleasingLobbyReservation}) {
        *work = true;
        assert(L4D2_OnHibernationEnter_Pre() == Plugin_Handled);
        *work = false;
    }
    g_hAutomaticGrace = 1;
    assert(L4D2_OnHibernationEnter_Pre() == Plugin_Handled);
    g_hAutomaticGrace = 0;
    g_hChangeMapTimer = 1;
    assert(L4D2_OnHibernationEnter_Pre() == Plugin_Handled);
    g_hChangeMapTimer = 0;
    g_hUnreserveTimer = 1;
    assert(L4D2_OnHibernationEnter_Pre() == Plugin_Handled);
    g_hUnreserveTimer = 0;
    assert(L4D2_OnHibernationEnter_Pre() == Plugin_Continue);

    OnLibraryRemoved("unrelated");
    assert(g_Runtime.hasHibernation && whenEmpty.BoolValue);
    OnLibraryRemoved(L4D2_HIBERNATION_LIBRARY);
    assert(!g_Runtime.hasHibernation && !whenEmpty.BoolValue && postgameDelay.IntValue == 1000);
    whenEmpty.BoolValue = true;
    OnHibernateWhenEmptyChanged(whenEmpty, "0", "1");
    assert(!whenEmpty.BoolValue);

    OnLibraryAdded(L4D2_HIBERNATION_LIBRARY);
    assert(g_Runtime.hasHibernation && !whenEmpty.BoolValue);
    whenEmpty.BoolValue = true;
    OnHibernateWhenEmptyChanged(whenEmpty, "0", "1");
    assert(whenEmpty.BoolValue);
}
'''
        self.run_adapter(harness + functions + cases)

    def test_unreserve_rechecks_cookie_and_players_before_reload(self):
        source = (SCRIPTING / "l4d2_restart_sv.sp").read_text()
        for cvar in ("sm_restartsv_unreserve", "sm_restartsv_unreserve_reload"):
            self.assertIn(f'CreateConVar("{cvar}", "1",', source)
        functions = "\n".join(body(source, name) for name in (
            "OnClientConnected", "OnClientDisconnect", "OnUnreserveTimer", "bReleaseLobbyReservation",
            "OnChangeMapTimer",
        ))
        functions = (functions.replace("public ", "").replace("const char[]", "const char*")
                     .replace(", _,", ", 0,").replace("delete g_hAutomaticGrace;", "g_hAutomaticGrace = 0;"))
        functions = re.sub(r"\bnull\b", "0", functions)
        harness = r'''
#include <cassert>
#include <cstdio>
#include <cstring>
using Handle = int;
using any = int;
enum Action { Plugin_Stop, Plugin_Continue };
struct ConVar { bool BoolValue; } g_cvUnreserve{true}, g_cvUnreserveReload{true};
const float LOBBY_RELEASE_DELAY = 3.0;
const int MaxClients = 10, TIMER_FLAG_NO_MAPCHANGE = 2, L4D2RestartReason_EmptyAfterMapChange = 1;
Handle g_hUnreserveTimer, g_hChangeMapTimer, g_hAutomaticGrace;
float g_fChangeMapGraceEnd;
int humans, g_iConnectedHumanPlayers, g_iChangeMapTimer, releases, reloads, restarts;
struct { bool hasLeft4DHooks = true; } g_Runtime;
bool g_bShutdown, failedRelease, g_bChangeMap, g_bSkipFirstEmptyRestart, g_bReleasingLobbyReservation;
char g_sUnreserveCookie[64];
const char* cookie = "";
bool IsFakeClient(int client) { return client == 9; }
void vRefreshPlayerCounts(int excludedClient = 0) { g_iConnectedHumanPlayers = humans - (excludedClient != 0); }
bool L4D_LobbyIsReserved() { return *cookie != '\0'; }
void L4D_GetLobbyReservation(char* value, size_t capacity) { std::snprintf(value, capacity, "%s", cookie); }
void L4D_LobbyUnreserve() {
    assert(g_bReleasingLobbyReservation);
    ++releases;
    if (!failedRelease) cookie = "";
}
bool StrEqual(const char* left, const char* right) { return std::strcmp(left, right) == 0; }
void GetCurrentMap(char* map, size_t capacity) { std::snprintf(map, capacity, "%s", "c1m4_atrium"); }
void vReloadMapAfterUnreserve(const char* map) {
    assert(g_bReleasingLobbyReservation && !L4D_LobbyIsReserved() && StrEqual(map, "c1m4_atrium"));
    ++reloads;
}
void vPrintDebug(const char*, ...) {}
void vRefreshChangeMapTimeRemaining() {}
void vCancelUnreserveTimer() { g_hUnreserveTimer = 0; }
void bTryAutomaticRestart(int) { ++restarts; }
Action OnUnreserveTimer(Handle);
bool bReleaseLobbyReservation(const char*);
Handle CreateTimer(float delay, Action (*)(Handle), any, int flags) {
    assert(delay > 0 && flags == TIMER_FLAG_NO_MAPCHANGE);
    return 1;
}
'''
        cases = r'''
int main() {
    auto disconnectLast = [](const char* reservation) {
        cookie = reservation;
        humans = 1;
        OnClientDisconnect(1);
        assert(g_hUnreserveTimer);
        humans = 0;
    };
    auto expireTimer = [] {
        assert(g_hUnreserveTimer);
        OnUnreserveTimer(g_hUnreserveTimer);
        assert(!g_hUnreserveTimer && !g_bReleasingLobbyReservation);
    };
    humans = 1;
    OnClientDisconnect(1);
    assert(!g_hUnreserveTimer && releases == 0);
    cookie = "old";
    humans = 2;
    OnClientDisconnect(1);
    assert(!g_hUnreserveTimer);
    humans = 1;
    OnClientDisconnect(9);
    assert(!g_hUnreserveTimer);
    disconnectLast("old");
    humans = 1;
    g_hAutomaticGrace = 7;
    OnClientConnected(9);
    assert(g_hAutomaticGrace == 7);
    OnClientConnected(2);
    assert(!g_hAutomaticGrace);
    assert(!g_hUnreserveTimer && releases == 0);

    disconnectLast("old");
    cookie = "new";
    expireTimer();
    assert(releases == 0 && L4D_LobbyIsReserved());

    disconnectLast("new");
    humans = 1;
    expireTimer();
    assert(releases == 0 && L4D_LobbyIsReserved());

    disconnectLast("new");
    failedRelease = true;
    expireTimer();
    assert(releases == 1 && reloads == 0 && L4D_LobbyIsReserved());
    disconnectLast("new");
    failedRelease = false;
    expireTimer();
    assert(releases == 2 && reloads == 1 && !L4D_LobbyIsReserved());

    disconnectLast("new");
    g_cvUnreserve.BoolValue = false;
    expireTimer();
    assert(releases == 2 && L4D_LobbyIsReserved());
    g_cvUnreserve.BoolValue = true;
    disconnectLast("new");
    g_cvUnreserveReload.BoolValue = false;
    expireTimer();
    assert(releases == 3 && reloads == 1 && !L4D_LobbyIsReserved());
    disconnectLast("new");
    g_cvUnreserveReload.BoolValue = true;
    g_bShutdown = true;
    expireTimer();
    assert(releases == 4 && reloads == 1 && !L4D_LobbyIsReserved());

    g_hChangeMapTimer = 1;
    g_bChangeMap = true;
    g_iChangeMapTimer = 7;
    assert(OnChangeMapTimer(2, false) == Plugin_Stop && g_bChangeMap && g_hChangeMapTimer == 1);
    assert(OnChangeMapTimer(1, true) == Plugin_Stop && restarts == 0);
    assert(!g_bChangeMap && !g_hChangeMapTimer && g_iChangeMapTimer == 0);
    g_hChangeMapTimer = 1;
    assert(OnChangeMapTimer(1, false) == Plugin_Stop && restarts == 1);
}
'''
        self.run_adapter(harness + functions + cases)

    def test_grace_wait_deadline_and_ownership(self):
        source = (SCRIPTING / "l4d2_restart_sv.sp").read_text()
        functions = "\n".join(body(source, name) for name in (
            "OnNativeRequestWait", "OnNativeReleaseWait", "OnRestartTimer",
            "OnRestartWaitReleased", "vAdvanceRestart",
        ))
        functions = re.sub(r"\bpublic ", "", functions)
        functions = functions.replace("delete g_hRestartTimer;", "g_hRestartTimer = 0;")
        functions = re.sub(r"\bnull\b", "0", functions)
        harness = r'''
#include <algorithm>
#include <cassert>
#include <cstdio>
#include <cstring>
#include <vector>
using Handle = int;
using any = int;
enum Action { Plugin_Stop };
constexpr int RESTART_ID_LENGTH = 48;
struct Waiters {
    std::vector<Handle> owners;
    int Length = 0;
    int FindValue(Handle owner) {
        auto it = std::find(owners.begin(), owners.end(), owner);
        return it == owners.end() ? -1 : int(it - owners.begin());
    }
    void Push(Handle owner) { owners.push_back(owner); ++Length; }
    void Erase(int index) { owners.erase(owners.begin() + index); --Length; }
} waiters, &g_aRestartWaiters = waiters;
bool g_bAcceptRestartWaits, g_bRestartCommandIssued, g_bRestartUnloadAccelerator = true;
bool g_bShutdown = true;
const char* g_sRestartId = "1795483206-a7f309cd79d2792b-1";
const char* supplied;
float now, g_fRestartGraceAt = 5.0, g_fRestartDeadline = 15.0, scheduled;
int callbacks, executed, expired;
Handle g_hRestartTimer, nextTimer;
float GetEngineTime() { return now; }
bool StrEqual(const char* one, const char* two) { return std::strcmp(one, two) == 0; }
void GetNativeString(int, char* out, size_t size) { std::snprintf(out, size, "%s", supplied); }
void RequestFrame(void (*)(any)) { ++callbacks; }
Handle CreateTimer(float delay, Action (*)(Handle)) { scheduled = now + delay; return ++nextTimer; }
void LogMessage(const char*, ...) { ++expired; }
void LogError(const char*, ...) { assert(false); }
void vExecuteRestart(bool unload) {
    assert(unload);
    if (!g_bRestartCommandIssued) { g_bRestartCommandIssued = true; ++executed; }
}
void OnRestartWaitReleased(any);
void vAdvanceRestart();
'''
        cases = r'''
int main() {
    supplied = g_sRestartId;
    assert(!OnNativeRequestWait(1, 1));
    g_bAcceptRestartWaits = true;
    assert(OnNativeRequestWait(1, 1) && OnNativeRequestWait(1, 1));
    assert(OnNativeRequestWait(2, 1) && waiters.Length == 2);
    g_bAcceptRestartWaits = false;
    vAdvanceRestart();
    const auto deadline = g_hRestartTimer;
    assert(scheduled == 15.0 && executed == 0);
    assert(!OnNativeReleaseWait(3, 1));
    assert(OnNativeReleaseWait(1, 1) && !OnNativeReleaseWait(1, 1) && callbacks == 0);
    supplied = "stale";
    assert(!OnNativeReleaseWait(2, 1));
    supplied = g_sRestartId;
    now = 2.0;
    assert(OnNativeReleaseWait(2, 1) && callbacks == 1);
    OnRestartWaitReleased(0);
    OnRestartTimer(deadline);
    assert(scheduled == 5.0 && executed == 0);
    now = 5.0;
    OnRestartTimer(g_hRestartTimer);
    OnRestartWaitReleased(0);
    assert(executed == 1 && expired == 0);

    g_bRestartCommandIssued = false;
    g_bAcceptRestartWaits = true;
    assert(OnNativeRequestWait(1, 1));
    g_bAcceptRestartWaits = false;
    vAdvanceRestart();
    now = 15.0;
    OnRestartTimer(g_hRestartTimer);
    assert(executed == 2 && expired == 1 && !OnNativeReleaseWait(1, 1));
}
'''
        self.run_adapter(harness + functions + cases)
