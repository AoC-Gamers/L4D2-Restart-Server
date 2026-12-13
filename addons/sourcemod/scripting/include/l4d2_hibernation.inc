// Minimal optional interface used by Restart Server.
#define L4D2_HIBERNATION_LIBRARY "l4d2_hibernation"
native bool L4D2_Hibernation_IsHibernating();
forward Action L4D2_OnHibernationEnter_Pre();

public Extension __ext_l4d2_hibernation =
{
	name = "L4D2 Hibernation Manager",
	file = "l4d2_hibernation.ext.2.l4d2",
	autoload = 0,
	required = 0,
};

public void __ext_l4d2_hibernation_SetNTVOptional()
{
	MarkNativeAsOptional("L4D2_Hibernation_IsHibernating");
}
