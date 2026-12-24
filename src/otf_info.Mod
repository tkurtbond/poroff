MODULE otf_info;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* otf_info: what troff reads of OpenType and TrueType fonts: each
   font's name, its named glyphs and their widths, its kerning pairs
   and their kerns, and its substitutions, by feature, all as troff
   sees them, widths and kerns in thousandths of an em. -c, -k, -n and
   -s choose the characters, kerning pairs, name and substitutions;
   none of them chooses all four. With more than one font, each line
   begins with the font's file.

   Ported from heirloom-doctools' troff/troff.d/otfdump.c (print,
   errprint, devinit, usage, dump, main, afmaddchar, kernpair), at
   2e9b0c6, installed as otf_info, under its licence, the CDDL
   (LICENSE.d/OPENSOLARIS.LICENSE). Its header:

	CDDL HEADER START

	The contents of this file are subject to the terms of the
	Common Development and Distribution License, Version 1.0 only
	(the "License").  You may not use this file except in compliance
	with the License.

	You can obtain a copy of the license at usr/src/OPENSOLARIS.LICENSE
	or http://www.opensolaris.org/os/licensing.
	See the License for the specific language governing permissions
	and limitations under the License.

	When distributing Covered Code, include this CDDL HEADER in each
	file and include the License file at usr/src/OPENSOLARIS.LICENSE.
	If applicable, add the following below this CDDL HEADER, with the
	fields enclosed by brackets "[]" replaced with your own identifying
	information: Portions Copyright [yyyy] [name of copyright owner]

	CDDL HEADER END

	Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)otfdump.c	1.15 (gritter) 3/16/06

   The C builds otf.c and afm.c into itself with DUMP defined, so
   that they print as they read. Here RoffOtf reads the font as troff
   does, and tells a Printer (RoffOtf.dumper) what the C prints, where
   it prints it (PLAN.md, Phase 16.3, #5a). The font is read on a
   device of no DESC file, of resolution 72000 and unitwidth 1, as the
   C's devinit makes it.

   What differs from the C, on purpose (PLAN.md, Phase 16.3;
   docs/user/differences.md):

   - #7b: a font that can't be opened or read is reported with the
     system's reason, "otf_info: FILE: cannot open: REASON"; the C
     gives no reason. A directory can't be read on any system.
   - Decision 11: a substitution of a glyph with no name is not
     printed, where the C passes NULL to printf. RoffOtf's own
     differences from otf.c show here too. *)

IMPORT S := RoffStrings, RoffArgs, RoffDiag, RoffOut, RoffInput,
  Getopt := RoffGetopt, Afm := RoffAfm, Dev := RoffDev, RoffOtf,
  UnixErrors;

CONST
  OptNames = "ckns";
  (* what is printed: the C's enum show *)
  ShowChars = 0; ShowKernPairs = 1; ShowSubstitutions = 2; ShowName = 3;

TYPE
  Printer = POINTER TO PrinterDesc;
  PrinterDesc = RECORD (RoffOtf.DumperDesc) END;

VAR
  show: SET;
  prname: BOOLEAN;  (* to begin each line with the font's file *)
  filename: S.String;  (* the font being read *)
  dev: Dev.Device;
  codes: Afm.Codes;

(* Begins a line of what kind s shows, if it is shown: print *)
PROCEDURE Shown(s: INTEGER): BOOLEAN;
BEGIN
  IF s IN show THEN
    IF prname THEN RoffOut.String(filename^); RoffOut.String(": ") END;
    RETURN TRUE
  END;
  RETURN FALSE
END Shown;

PROCEDURE (p: Printer) Name*(name-: ARRAY OF CHAR);
BEGIN
  IF Shown(ShowName) THEN
    RoffOut.String("name "); RoffOut.String(name); RoffOut.Ln
  END
END Name;

PROCEDURE (p: Printer) Char*(name-: ARRAY OF CHAR; width: LONGINT);
BEGIN
  IF Shown(ShowChars) THEN
    RoffOut.String("char "); RoffOut.String(name);
    RoffOut.String(" width "); RoffOut.Int(width); RoffOut.Ln
  END
END Char;

PROCEDURE (p: Printer) KernPair*(first-, second-: ARRAY OF CHAR;
    width: LONGINT);
BEGIN
  IF Shown(ShowKernPairs) THEN
    RoffOut.String("kernpair "); RoffOut.String(first); RoffOut.Char(" ");
    RoffOut.String(second); RoffOut.String(" width "); RoffOut.Int(width);
    RoffOut.Ln
  END
END KernPair;

PROCEDURE (p: Printer) Substitution*(feature-, first-, second-: ARRAY OF CHAR);
BEGIN
  IF Shown(ShowSubstitutions) THEN
    RoffOut.String("feature "); RoffOut.String(feature);
    RoffOut.String(" substitution "); RoffOut.String(first);
    RoffOut.Char(" "); RoffOut.String(second); RoffOut.Ln
  END
END Substitution;

(* "otf_info: msg": errprint, for RoffOtf's messages, which begin with
   the font's file *)
PROCEDURE Report(msg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(msg); RoffDiag.Ln; RoffDiag.End
END Report;

(* "otf_info: a b" *)
PROCEDURE Report2(a-, b-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(a); RoffDiag.String(b); RoffDiag.Ln;
  RoffDiag.End
END Report2;

(* "otf_info: FILE: what: REASON", REASON the system's message for
   code *)
PROCEDURE Failure(what-: ARRAY OF CHAR; code: INTEGER);
  VAR err: UnixErrors.Error; i: LONGINT;
BEGIN
  (* SetSystem's text is "<what>: <message>": an empty what leaves
     ": " *)
  UnixErrors.SetSystem(err, code, "");
  RoffDiag.Begin; RoffDiag.String(filename^); RoffDiag.String(": ");
  RoffDiag.String(what);
  i := 0;
  WHILE err.text[i] # 0X DO RoffDiag.Char(err.text[i]); INC(i) END;
  RoffDiag.Ln; RoffDiag.End
END Failure;

(* The font file name's last part, less any .suffix, as the C makes
   a->base: a TrueType font with no PostScript name is called by it *)
PROCEDURE Base(name-: ARRAY OF CHAR): S.String;
  VAR b: S.String; dot: LONGINT;
BEGIN
  b := S.Basename(name);
  dot := S.Length(b^);
  WHILE (dot > 0) & (b[dot - 1] # ".") DO DEC(dot) END;
  IF dot > 0 THEN b[dot - 1] := 0X; b := S.New(b^) END;
  RETURN b
END Base;

(* Prints what is shown of the font in the file name; FALSE if it
   can't be read: dump *)
PROCEDURE Dump(name: S.String): BOOLEAN;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; buf: S.String;
    size: LONGINT; a: Afm.Font;
BEGIN
  filename := name;
  IF ~RoffInput.Open(name^, r, err) THEN
    Failure("cannot open", err.code); RETURN FALSE
  END;
  (* Linux reads no directory, NetBSD its bytes: none is read here *)
  IF RoffInput.IsDirectory(r) THEN
    RoffInput.Close(r);
    Report2(name^, ": cannot read: Is a directory"); RETURN FALSE
  END;
  RoffInput.ReadAll(r, buf, size);
  IF r.failed THEN
    RoffDiag.Begin; RoffDiag.String(name^);
    RoffDiag.String(": cannot read: "); RoffDiag.String(r.error);
    RoffDiag.Ln; RoffDiag.End;
    RoffInput.Close(r); RETURN FALSE
  END;
  RoffInput.Close(r);
  a := Afm.New(name^, name^, 0, dev, codes);
  a.base := Base(name^);
  RETURN Afm.otf(a, buf^, size)
END Dump;

PROCEDURE Usage;
BEGIN
  RoffDiag.Begin; RoffDiag.String("usage: "); RoffDiag.String(RoffDiag.name^);
  RoffDiag.String(" [-ckns] font ..."); RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Exit(2)
END Usage;

VAR
  p: Getopt.Parser; ch: CHAR; arg, name: S.String; i: INTEGER;
  failed: BOOLEAN; printer: Printer;

BEGIN
  name := RoffArgs.Get(0); name := S.Basename(name^);
  RoffDiag.SetName(name^);
  dev := Dev.Plain(72000, 1); codes := Afm.NewCodes();
  Afm.report := Report;
  NEW(printer); RoffOtf.dumper := printer;
  show := {};
  p := Getopt.New(OptNames);
  WHILE Getopt.Next(p, ch, arg) DO
    CASE ch OF
    | "c": INCL(show, ShowChars)
    | "k": INCL(show, ShowKernPairs)
    | "n": INCL(show, ShowName)
    | "s": INCL(show, ShowSubstitutions)
    ELSE Usage
    END
  END;
  IF show = {} THEN show := {ShowChars .. ShowName} END;
  IF p.count < 1 THEN Usage END;
  prname := p.count > 1;
  failed := FALSE;
  FOR i := 0 TO p.count - 1 DO
    IF ~Dump(Getopt.Operand(p, i)) THEN failed := TRUE END
  END;
  IF failed THEN RoffDiag.Exit(1) END;
  RoffDiag.Exit(0)
END otf_info.
