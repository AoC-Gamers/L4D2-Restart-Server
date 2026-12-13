#if defined _l4d2_restart_sv_included
	#endinput
#endif
#define _l4d2_restart_sv_included

#define L4D2_RESTART_SV_LIBRARY "l4d2_restart_sv"

/** Automatic triggers owned by l4d2_restart_sv. */
enum L4D2RestartReason
{
	L4D2RestartReason_EmptyAfterMapChange = 0,
	L4D2RestartReason_LastHumanDisconnected,
	L4D2RestartReason_ConfoglUnloaded,
	L4D2RestartReason_SteamRequest,
	L4D2RestartReason_PluginUnload
};

/**
 * Called synchronously after the provider's eligibility checks and before it
 * starts an automatic restart. Return promptly with a decision for this
 * attempt. The provider calls all subscribers and uses the highest result.
 *
 * An automatic request remains cancellable during its empty-server grace.
 * After a nonzero grace the provider asks again with the same reason and
 * signal before sealing. Keep the decision safe to repeat.
 * If still eligible, it proceeds to L4D2Restart_OnPrepare, where consumers can
 * acquire waits for asynchronous work. Explicit stop commands bypass this
 * decision and use the same preparation flow.
 *
 * @param reason     Trigger for this automatic restart.
 * @param stopSignal Server console command ("quit", "_restart", or "crash").
 * @return           Plugin_Continue to allow or Plugin_Handled to reject.
 *                   Plugin_Stop also rejects. Plugin_Changed allows.
 */
forward Action L4D2Restart_OnAutomaticRestartRequested(L4D2RestartReason reason, const char[] stopSignal);

/**
 * Fired synchronously after L4D2Restart_OnPrepare, before the provider arms
 * a timer or issues the stop command.
 *
 * Use this notification for best-effort asynchronous work. To hold the
 * restart while work is pending, acquire a wait in L4D2Restart_OnPrepare.
 *
 * @param stopSignal   Server console command ("quit", "_restart", or "crash").
 * @param graceSeconds Remaining base grace after preparation, in seconds.
 *                     Zero for automatic restarts whose empty grace has elapsed.
 */
forward void L4D2Restart_OnServerRestartScheduled(const char[] stopSignal, float graceSeconds);

/**
 * Fired synchronously at the start of a controlled server restart. This is the
 * only callback in which consumers can acquire a wait.
 *
 * All waits share the same deadline. When all waits are released, the restart
 * follows the base grace period. At the deadline, the restart proceeds even if
 * waits are still pending. Unloading the provider or failing to create the
 * timer can cause an earlier stop.
 *
 * @param requestId      Opaque restart ID prefixed with a Unix timestamp in
 *                       seconds. Copy the full ID for deferred callbacks.
 * @param stopSignal     Server console command ("quit", "_restart", or "crash").
 * @param maxWaitSeconds Remaining seconds at preparation until the shared deadline.
 *                       Zero disables waits.
 */
forward void L4D2Restart_OnPrepare(const char[] requestId, const char[] stopSignal, float maxWaitSeconds);

/**
 * Acquires one wait for the calling plugin during L4D2Restart_OnPrepare.
 * Repeated successful calls by the same plugin share a single wait.
 *
 * @param requestId Exact ID received in L4D2Restart_OnPrepare.
 * @return          True if the caller holds a wait. False if the ID differs
 *                  or the restart is no longer accepting waits.
 */
native bool L4D2Restart_RequestWait(const char[] requestId);

/**
 * Releases the calling plugin's wait when its asynchronous work finishes.
 * Releasing the last wait after preparation schedules a restart check on the
 * next frame. The remaining base grace period still applies.
 *
 * @param requestId Exact ID used to acquire the wait.
 * @return          True if the caller's wait was released. False if the ID
 *                  differs, the restart is no longer pending, or the caller
 *                  holds no wait.
 */
native bool L4D2Restart_ReleaseWait(const char[] requestId);

#if !defined REQUIRE_PLUGIN
public void __pl_l4d2_restart_sv_SetNTVOptional()
{
	MarkNativeAsOptional("L4D2Restart_RequestWait");
	MarkNativeAsOptional("L4D2Restart_ReleaseWait");
}
#endif

public SharedPlugin __pl_l4d2_restart_sv =
{
	name = L4D2_RESTART_SV_LIBRARY,
	file = "l4d2_restart_sv.smx",
#if defined REQUIRE_PLUGIN
	required = 1,
#else
	required = 0,
#endif
};
