MODULE GrapMain;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapMain: grap's command, and its reading of its input files line
   by line, copying what is outside the graphs and parsing each graph:
   main.c's main, setdefaults and getdata, and print.c's setup and
   do_first.

   Ported from heirloom-doctools' grap/main.c and grap/print.c at
   2e9b0c6, under their licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/grap/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)main.c	1.6 (gritter) 12/25/06

   What the C does, which this keeps:
   - A line is read whole, and the graph's own lines are then read from
     the same file by the lexer, so a graph begins on the line after
     ".G1", and the lines after its ".G2" are read here again.
   - ".G1" must be the line's first three bytes; ".G1 rest" is written
     ".PS rest", then "scale = 1" and a ".lf" naming the next line.
     After the graph, ".PE" and a ".lf" naming the line after the
     ".G2".
   - ".lf N name" sets the line and the file's name, and is written
     out; ".lf" with no number written so keeps the number the last
     ".lf" of this file gave. Any other line is copied up to its first
     NUL, as fputs copies it.
   - Every argument beginning "-" is an option, up to the first that
     doesn't ("-" alone too, and any letter but d, l, S and U, which
     are skipped). -d traces, writing the version on standard error;
     -l reads no grap.defines; -S runs no sh command; -U undoes -S.
   - The first graph begins with "copy" of grap.defines (not with -l)
     and "define pid /N/", N the process's id, pushed back to be read
     before its first line; if grap.defines can't be opened, "grap
     warning: can't open ..." on standard error (the C left errno set
     for the next message's perror; not here, chunk 1's #4b).
   - A file that can't be opened is "grap: can't open name", and exit
     1.

   What it fixes (decision 11): ".lf" with no number as the file's
   first gave what the stack held (0 here).

   What it changes, by the user's choices of 2026-12-14 (PLAN.md,
   Phase 12):
   - #2b: after a syntax error the graph is given up as pic's is: what
     was pending dropped, the file's lines skipped through the ".G2",
     none of the graph's own output written (its ".PS" and ".PE" are);
     the C read the rest of the error's line and wrote the rest of the
     graph as text.
   - #3b: the exit status is 1 if any graph had an error; the C's was
     0. *)

IMPORT Platform, RoffArgs, RoffDiag, RoffInput, RoffOut, RoffStrings,
  RoffData, UnixErrors, GrapSym, GrapInput, GrapLex, GrapFor, GrapOut;

CONST
  FrameHt = 2.0D0;  (* FRAMEHT and the rest of grap.h's defaults *)
  FrameWid = 3.0D0;
  TickLen = 0.1D0;
  Slop = 1.001D0;

TYPE
  Str = RoffStrings.String;

VAR
  parse*: PROCEDURE;  (* yyparse, the graph's tokens read *)
  newGraph*: PROCEDURE;  (* the rest of setup's reset, for the graph's
    statements: NIL until they are ported *)
  codegen*: BOOLEAN;  (* the graph is to be written *)
  anyerr*: INTEGER;  (* graphs with errors *)
  lib*: BOOLEAN;  (* grap.defines read: not -l *)
  libDefines*: Str;  (* lib_defines, grap.defines' name *)
  ticklen*: LONGREAL;  (* the ticks' length, from "ticklen" *)
  pid*: INTEGER;  (* the process's id, for "define pid" *)
  version*: ARRAY 48 OF CHAR;  (* version.c's, which -d prints *)
  firstG1: BOOLEAN;  (* no graph has begun yet *)

(* setdefaults: the built-in variables' first values *)
PROCEDURE SetDefaults*;
VAR f: LONGREAL;

  PROCEDURE Set(name-: ARRAY OF CHAR; val: LONGREAL);
  BEGIN
    f := GrapSym.SetVar(GrapSym.Lookup(name, TRUE), val)
  END Set;

BEGIN
  Set("frameht", FrameHt); Set("framewid", FrameWid);
  Set("ticklen", TickLen); Set("slop", Slop)
END SetDefaults;

(* do_first: "define pid" and "copy" of grap.defines pushed back, the
   copy to be read first *)
PROCEDURE DoFirst;
VAR s: Str; b: ARRAY 48 OF CHAR; n: ARRAY 24 OF CHAR; i, k, v: INTEGER;
  r: RoffInput.Reader; err: UnixErrors.Error;
BEGIN
  v := pid; k := 0;
  REPEAT n[k] := CHR(ORD("0") + v MOD 10); v := v DIV 10; INC(k) UNTIL v = 0;
  b := "define pid /"; i := SHORT(RoffStrings.Length(b));
  WHILE k > 0 DO DEC(k); b[i] := n[k]; INC(i) END;
  b[i] := "/"; b[i + 1] := 0AX; b[i + 2] := 0X;
  GrapInput.PbStr(RoffStrings.New(b)); GrapInput.ringOff := TRUE;
  IF lib THEN
    IF RoffInput.Open(libDefines^, r, err) THEN
      RoffInput.Close(r);
      b[0] := '"'; b[1] := 0AX; b[2] := 0X;
      s := RoffStrings.Concat3('copy "', libDefines^, b);
      GrapInput.PbStr(s)
    ELSE
      RoffDiag.Start; RoffDiag.String("grap warning: can't open ");
      RoffDiag.String(libDefines^); RoffDiag.Ln; RoffDiag.End
    END
  END
END DoFirst;

(* setup: done at each ".G1" *)
PROCEDURE Setup;
BEGIN
  GrapSym.Reset;
  IF newGraph # NIL THEN newGraph END;
  GrapOut.Clear;
  ticklen := GrapSym.GetVar(GrapSym.Lookup("ticklen", FALSE));
  IF firstG1 THEN firstG1 := FALSE; DoFirst END;
  codegen := FALSE; GrapInput.synerr := FALSE;
  GrapInput.NewGraph
END Setup;

(* A graph given up after a syntax error that ended the parse before
   its ".G2": the pending input dropped, and the file's lines skipped
   through the ".G2", none of them written, as pic's picture is (the
   user's #2b of 2026-12-14) *)
PROCEDURE GiveUp;
VAR line: Str; len: LONGINT; f: INTEGER;  (* f: the input file, files[0] *)
BEGIN
  GrapInput.Abandon; GrapLex.Abandon; GrapFor.Abandon;
  f := 0; line := NIL;
  IF ~GrapInput.atBol THEN  (* the rest of the line the error was on *)
    IF RoffInput.ReadLine(GrapInput.files[f].reader, line, len) THEN
      INC(GrapInput.files[f].lineno)
    END
  END;
  LOOP
    IF ~RoffInput.ReadLine(GrapInput.files[f].reader, line, len) THEN EXIT END;
    INC(GrapInput.files[f].lineno);
    IF (line[0] = ".") & (line[1] = "G") & (line[2] = "2") THEN EXIT END
  END
END GiveUp;

(* the word at line[i], after white space, as sscanf's "%s" reads it,
   or NIL if there is none *)
PROCEDURE Word(line-: ARRAY OF CHAR; i: LONGINT): Str;
VAR j: LONGINT;
BEGIN
  WHILE RoffStrings.IsSpace(line[i]) DO INC(i) END;
  j := i;
  WHILE (line[j] # 0X) & ~RoffStrings.IsSpace(line[j]) DO INC(j) END;
  IF j = i THEN RETURN NIL END;
  RETURN RoffStrings.Sub(line, i, j - i)
END Word;

(* getdata: the current file read, its graphs parsed *)
PROCEDURE GetData*;
VAR line, name: Str; len, j: LONGINT; ln, n: INTEGER;
BEGIN
  ln := 0;
  GrapInput.files[0].lineno := 0;
  GrapInput.PrintLf(1, GrapInput.files[0].name);
  line := NIL;
  WHILE RoffInput.ReadLine(GrapInput.files[0].reader, line, len) DO
    INC(GrapInput.files[0].lineno);
    IF (line[0] = ".") & (line[1] = "G") & (line[2] = "1") THEN
      Setup;
      RoffOut.String(".PS");  (* ".G1 w" to ".PS w" *)
      name := RoffStrings.Sub(line^, 3, len - 3); RoffOut.String(name^);
      RoffOut.String("scale = 1"); RoffOut.Ln;  (* "defends against cip users" *)
      GrapInput.PrintLf(GrapInput.files[0].lineno + 1, NIL);
      parse;
      IF GrapInput.synerr THEN
        INC(anyerr); GrapOut.Clear;
        IF ~GrapInput.fileG2 THEN GiveUp END
      END;
      RoffOut.String(".PE"); RoffOut.Ln;
      GrapInput.PrintLf(GrapInput.files[0].lineno + 1, NIL);
      RoffOut.Flush
    ELSIF (line[0] = ".") & (line[1] = "l") & (line[2] = "f") THEN
      (* sscanf "%d %s": with no number, ln is the last one's *)
      j := 3; n := RoffStrings.Strtol(line^, j);
      name := NIL;
      IF j > 3 THEN ln := n; name := Word(line^, j) END;
      GrapInput.files[0].lineno := ln;
      IF name # NIL THEN GrapInput.files[0].name := name END;
      GrapInput.PrintLf(ln, name)
    ELSE
      RoffOut.String(line^)
    END
  END
END GetData;

(* main: the options, then each file named read, or the standard
   input if none is; the exit status 1 if any graph had an error *)
(* main: grap's command line, named name (argv[0]), with thePid the
   process's (the "pid" definition's); the tests give both fixed *)
PROCEDURE Run*(name: ARRAY OF CHAR; thePid: INTEGER);
VAR k: INTEGER; a, msg: Str; r: RoffInput.Reader; err: UnixErrors.Error;
BEGIN
  RoffDiag.SetName(name);
  k := 1;
  LOOP
    IF k = RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(k);
    IF a[0] # "-" THEN EXIT END;
    IF a[1] = "d" THEN
      GrapSym.dbg := TRUE; GrapOut.direct := TRUE;
      RoffDiag.Start; RoffDiag.String(version); RoffDiag.Ln; RoffDiag.End
    ELSIF a[1] = "l" THEN lib := FALSE
    ELSIF a[1] = "S" THEN GrapInput.sflag := TRUE
    ELSIF a[1] = "U" THEN GrapInput.sflag := FALSE
    END;
    INC(k)
  END;
  SetDefaults;
  pid := thePid;
  IF k = RoffArgs.count THEN
    GrapInput.SetInput(RoffInput.OpenStdin("-"), RoffStrings.New("-"));
    GetData
  ELSE
    WHILE k < RoffArgs.count DO
      a := RoffArgs.Get(k);
      IF ~RoffInput.Open(a^, r, err) THEN
        RoffOut.Flush;
        msg := RoffStrings.Concat("grap: can't open ", a^);
        RoffDiag.Start; RoffDiag.String(msg^); RoffDiag.Ln; RoffDiag.End;
        RoffDiag.Exit(1)
      END;
      GrapInput.SetInput(r, a);
      GetData;
      RoffInput.Close(r);
      INC(k)
    END
  END;
  (* 1 if any graph had an error (the user's #3b of 2026-12-14): the
     C's was 0 *)
  IF anyerr > 0 THEN RoffDiag.Exit(1) ELSE RoffDiag.Exit(0) END
END Run;

PROCEDURE Main*;
VAR a: Str;
BEGIN
  a := RoffArgs.Get(0); Run(a^, Platform.PID)
END Main;

BEGIN
  parse := NIL; newGraph := NIL; codegen := FALSE; anyerr := 0;
  lib := TRUE; libDefines := RoffData.grapDefs; ticklen := 0;
  pid := 0; firstG1 := TRUE;
  version := "version Dec 30, 1995 5.7 (gritter) 12/25/06";
  version[20] := 09X
END GrapMain.
