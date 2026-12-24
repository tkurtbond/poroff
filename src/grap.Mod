MODULE grap;

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* grap: the command. Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE), as grap's main.c, which GrapMain ports.
   GrapParse and GrapPrint are imported so their bodies set GrapMain's
   hooks. *)

IMPORT GrapParse, GrapPrint, GrapMain;

BEGIN
  GrapMain.Main
END grap.
