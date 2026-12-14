MODULE grap;

(* grap: the command. Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE), as grap's main.c, which GrapMain ports.
   GrapParse and GrapPrint are imported so their bodies set GrapMain's
   hooks. *)

IMPORT GrapParse, GrapPrint, GrapMain;

BEGIN
  GrapMain.Main
END grap.
