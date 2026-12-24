MODULE vgrind;
(*
 * Translated from a shell script to Oberon-2 for poroff, from the
 * Heirloom Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* vgrind: a program set by troff in vgrind's style, through vfontedpr,
   troff with the vgrind macros, dpost and the printer.

   Ported from heirloom-doctools' vgrind/vgrind.sh, at 2e9b0c6, under
   its licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	vgrind
	Copyright (c) 1999-2000 by Sun Microsystems, Inc.
	All rights reserved.

	from OpenSolaris	"vgrind.ksh	1.4	05/06/12 SMI"

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved.  The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	      This is a rewrite in sh of a rewrite in ksh of the command
		originally written in csh whose last incarnation was:
	      vgrind.csh 1.16 96/10/14 SMI; from UCB 5.3 (Berkeley) 11/13/85

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)vgrind.sh	1.3 (gritter) 10/22/05

   What vgrind does, as the script:
   - vgrind [options] [file ...]: the options are getopts'
     "2d:fh:l:no:P:s:tT:wWx". -2 gives vfontedpr -2 and dpost "-p l";
     -d file (readable, or "file not readable"), -h header, -llang,
     -n, -ssize and -x go to vfontedpr, -w as its -t; -o and -T go to
     troff; -P names the printer; -W does nothing. "bad option -z" and
     "missing argument to option -d", status 1. -f is incompatible
     with -2, -P and -t, and -t with -2 and -P.
   - vfontedpr (from RoffData.libexecDir) | troff -i -t with the
     vgrind macros | dpost | lp: with -t, troff's ditroff is the
     output, with no dpost; with -f, the macros then vfontedpr's
     output, unformatted. The output is printed with -P's printer, or
     with the default printer if standard output is a terminal and
     lpstat -d names one; else it is the output. TROFF, VFONTEDPR,
     TMAC_VGRIND and LP name the programs and the macros in place of
     poroff's own (an empty one is as if not set, as ${X:-y} has it),
     LP's base name lp (-dprinter) or lpr (-Pprinter), else "unknown
     print program", status 1.
   - With ./index readable, troff gets -rx1, so that the macros .tm
     each procedure's name, file and page; troff's standard error goes
     after what is kept of the old index, and the whole is sorted as
     sort -dfu +0 -2 sorts it (the key the line to the end of its
     second field, blanks and letters and digits alone compared, case
     folded, the first of equal keys kept) into index.

   What poroff does differently (PLAN.md, Phase 16.1, chunk 3):
   - The programs are run with no shell (#1a), each reading the one
     before's output directly, through UnixProcesses.SetInputFrom; an
     argument is taken as it is, so a ' in a header or a file's name
     is one, where the script's eval broke on it.
   - lpstat -d is run only when standard output is a terminal and -P
     isn't given (#2b), with its standard error thrown away, through
     env LC_ALL=C as the script runs it; if it can't be run, there is
     no default printer.
   - The status is that of the first program that fails, in the
     pipeline's order, or 0 (#3c), with -f too (vfontedpr's), where
     the script's was its last command's (and with ./index, rm's). A
     program that can't be run gets "vgrind: ", its path and the
     system's message, status 127, the later ones not run.
   - -d '' is "-d : file not readable", status 1 (#4a); the script's
     [ -r ] passed it, and vfontedpr took the next argument.
   - An old index entry is dropped when its second field is the name
     of a file formatted, as it is given (#5a); the script meant to,
     but its sed lines named the files quoted and joined, and matched
     none.
   - With -f, macros that can't be read are said so, "vgrind: ", the
     path and the message, status 1, and vfontedpr's text follows, as
     cat gives it. *)

IMPORT S := RoffStrings, RoffArgs, RoffData, RoffDiag, Utf8, Unicode,
  UnixErrors, UnixFiles, UnixProcesses, UnixTerminals;

CONST
  BufSize = 8192;
  IndexName = "index";
  IndexMode = 1B6H;	(* 666 octal, less the umask, as > makes it *)

TYPE
  Strings = POINTER TO ARRAY OF S.String;
  List = RECORD s: Strings; n: LONGINT END;

  Line = RECORD line, key: S.String END;
  Lines = POINTER TO ARRAY OF Line;

VAR
  vfArgs, troffOpts, dpostOpts, files: List;
  filter, tspec, twospec, pspec: BOOLEAN;
  printer: S.String;
  troff, vfontedpr, macros, dpost, lp: S.String;

PROCEDURE Init(VAR l: List);
BEGIN NEW(l.s, 8); l.n := 0
END Init;

PROCEDURE Add(VAR l: List; s-: ARRAY OF CHAR);
  VAR b: Strings; i: LONGINT;
BEGIN
  IF l.n >= LEN(l.s^) THEN
    NEW(b, 2 * LEN(l.s^));
    FOR i := 0 TO l.n - 1 DO b[i] := l.s[i] END;
    l.s := b
  END;
  l.s[l.n] := S.New(s); INC(l.n)
END Add;

PROCEDURE AddAll(cmd: UnixProcesses.Command; VAR l: List);
  VAR i: LONGINT;
BEGIN
  FOR i := 0 TO l.n - 1 DO UnixProcesses.Add(cmd, l.s[i]^) END
END AddAll;

PROCEDURE Fail(s1-, s2-, s3-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String("vgrind: "); RoffDiag.String(s1);
  RoffDiag.String(s2); RoffDiag.String(s3); RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Exit(1)
END Fail;

(* "vgrind: " and err's text, "path: message" *)
PROCEDURE Report(VAR err: UnixErrors.Error; what-: ARRAY OF CHAR);
BEGIN
  UnixErrors.SetSystem(err, err.code, what);
  RoffDiag.Start; RoffDiag.String("vgrind: "); RoffDiag.String(err.text);
  RoffDiag.Ln; RoffDiag.End
END Report;

(* The environment variable name's value, or def if it is unset or
   empty *)
PROCEDURE Program(name-: ARRAY OF CHAR; def: S.String): S.String;
  VAR v: S.String;
BEGIN
  v := RoffArgs.Getenv(name);
  IF (v = NIL) OR (v[0] = 0X) THEN v := def END;
  RETURN v
END Program;

(* Writes s[0, n) to fd, all of it, or as much as goes before a
   failure *)
PROCEDURE WriteAll(fd: LONGINT; VAR s: ARRAY OF CHAR; n: LONGINT;
    VAR err: UnixErrors.Error): BOOLEAN;
  VAR pos, w: LONGINT;
BEGIN
  pos := 0;
  WHILE pos < n DO
    IF ~UnixFiles.Write(fd, s, pos, n - pos, w, err) THEN RETURN FALSE END;
    INC(pos, w)
  END;
  RETURN TRUE
END WriteAll;

(* Everything to be read from fd, to its end or a failure; its length
   in n *)
PROCEDURE ReadAll(fd: LONGINT; VAR n: LONGINT): S.String;
  VAR b, c: S.String; m, i: LONGINT; err: UnixErrors.Error;
BEGIN
  NEW(b, BufSize); n := 0;
  LOOP
    IF n = LEN(b^) THEN
      NEW(c, 2 * LEN(b^));
      FOR i := 0 TO n - 1 DO c[i] := b[i] END;
      b := c
    END;
    IF ~UnixFiles.Read(fd, b^, n, LEN(b^) - n, m, err) OR (m = 0) THEN EXIT END;
    INC(n, m)
  END;
  RETURN b
END ReadAll;

(* An option's argument is readable, as the script's [ -r ] has it *)
PROCEDURE Readable(path-: ARRAY OF CHAR): BOOLEAN;
  VAR fd: LONGINT; err: UnixErrors.Error;
BEGIN
  IF (path[0] = 0X) OR ~UnixFiles.OpenRead(path, {}, fd, err) THEN RETURN FALSE END;
  UnixFiles.Close(fd);
  RETURN TRUE
END Readable;

PROCEDURE Option(c: CHAR; arg: S.String);
  VAR o: ARRAY 3 OF CHAR; t: S.String;
BEGIN
  o[0] := "-"; o[1] := c; o[2] := 0X;
  CASE c OF
  | "2": Add(vfArgs, "-2"); Add(dpostOpts, "-p"); Add(dpostOpts, "l"); twospec := TRUE
  | "d":
      Add(vfArgs, "-d"); Add(vfArgs, arg^);
      IF ~Readable(arg^) THEN Fail("-d ", arg^, ": file not readable") END
  | "f": filter := TRUE; Add(vfArgs, "-f")
  | "h": Add(vfArgs, "-h"); Add(vfArgs, arg^)
  | "l", "s": t := S.Concat(o, arg^); Add(vfArgs, t^)
  | "n", "x": Add(vfArgs, o)
  | "o", "T": t := S.Concat(o, arg^); Add(troffOpts, t^)
  | "P": printer := arg; pspec := TRUE
  | "t": tspec := TRUE
  | "W":
  | "w": Add(vfArgs, "-t")
  END
END Option;

(* The options, as getopts reads them; the index of the first file *)
PROCEDURE Options(): INTEGER;
  VAR k: INTEGER; i, n: LONGINT; a, arg: S.String; c: CHAR;
    o: ARRAY 2 OF CHAR;
BEGIN
  k := 1;
  LOOP
    IF k >= RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(k);
    IF (a[0] # "-") OR (a[1] = 0X) THEN EXIT END;
    IF (a[1] = "-") & (a[2] = 0X) THEN INC(k); EXIT END;
    i := 1; n := S.Length(a^);
    WHILE i < n DO
      c := a[i]; INC(i); o[0] := c; o[1] := 0X;
      IF (c = "d") OR (c = "h") OR (c = "l") OR (c = "o") OR (c = "P")
          OR (c = "s") OR (c = "T") THEN
        IF i < n THEN arg := S.Sub(a^, i, n - i); i := n
        ELSE
          INC(k);
          IF k >= RoffArgs.count THEN Fail("missing argument to option -", o, "") END;
          arg := RoffArgs.Get(k)
        END;
        Option(c, arg)
      ELSIF (c = "2") OR (c = "f") OR (c = "n") OR (c = "t") OR (c = "W")
          OR (c = "w") OR (c = "x") THEN
        Option(c, NIL)
      ELSE
        Fail("bad option -", o, "")
      END
    END;
    INC(k)
  END;
  RETURN k
END Options;

(* s with the first occurrence of t taken out *)
PROCEDURE Without(s: S.String; t-: ARRAY OF CHAR): S.String;
  VAR i, j, n, m: LONGINT; a, b: S.String;
BEGIN
  n := S.Length(s^); m := S.Length(t);
  WHILE i + m <= n DO
    j := 0;
    WHILE (j < m) & (s[i + j] = t[j]) DO INC(j) END;
    IF j = m THEN
      a := S.Sub(s^, 0, i); b := S.Sub(s^, i + m, n - i - m);
      RETURN S.Concat(a^, b^)
    END;
    INC(i)
  END;
  RETURN s
END Without;

(* The default printer, as the script makes it of lpstat -d's output:
   each line's "no system default destination" taken out, the words
   left joined by single blanks (echo), and "system default
   destination: " taken out; NIL if there is none *)
PROCEDURE DefaultPrinter(): S.String;
  VAR cmd: UnixProcesses.Command; p: UnixProcesses.Process;
    err: UnixErrors.Error; out, line, all, w: S.String; n, i, j: LONGINT;
BEGIN
  cmd := UnixProcesses.NewCommand("env");
  UnixProcesses.Add(cmd, "LC_ALL=C"); UnixProcesses.Add(cmd, "lpstat");
  UnixProcesses.Add(cmd, "-d");
  UnixProcesses.SetInput(cmd, UnixProcesses.null);
  UnixProcesses.SetOutput(cmd, UnixProcesses.pipe);
  UnixProcesses.SetError(cmd, UnixProcesses.null);
  IF ~UnixProcesses.Start(cmd, p, err) THEN RETURN NIL END;
  out := ReadAll(p.out, n);
  IF UnixProcesses.Wait(p, err) THEN END;
  UnixProcesses.Close(p);
  all := S.New(""); i := 0;
  WHILE i < n DO
    j := i;
    WHILE (j < n) & (out[j] # 0AX) DO INC(j) END;
    line := Without(S.Sub(out^, i, j - i), "no system default destination");
    all := S.Concat3(all^, line^, " ");
    i := j + 1
  END;
  (* echo $x: the words, each after one blank *)
  line := S.New(""); i := 0; n := S.Length(all^);
  LOOP
    WHILE (i < n) & ((all[i] = " ") OR (all[i] = 09X)) DO INC(i) END;
    IF i = n THEN EXIT END;
    j := i;
    WHILE (j < n) & (all[j] # " ") & (all[j] # 09X) DO INC(j) END;
    w := S.Sub(all^, i, j - i);
    IF line[0] = 0X THEN line := w ELSE line := S.Concat3(line^, " ", w^) END;
    i := j
  END;
  IF line[0] = 0X THEN RETURN NIL END;
  RETURN Without(line, "system default destination: ")
END DefaultPrinter;

(* A finished process's status, as a shell gives it *)
PROCEDURE Status(p: UnixProcesses.Process): INTEGER;
  VAR err: UnixErrors.Error; k: INTEGER;
BEGIN
  k := 1;
  IF UnixProcesses.Wait(p, err) THEN
    IF p.exited THEN k := p.status ELSE k := 128 + p.status END
  END;
  UnixProcesses.Close(p);
  RETURN k
END Status;

(* -f: the macros, then vfontedpr's output *)
PROCEDURE Filter(): INTEGER;
  VAR fd, n: LONGINT; err: UnixErrors.Error; b: S.String;
    cmd: UnixProcesses.Command; p: UnixProcesses.Process; k, st: INTEGER;
BEGIN
  st := 0;
  IF UnixFiles.OpenRead(macros^, {}, fd, err) THEN
    b := ReadAll(fd, n); UnixFiles.Close(fd);
    IF WriteAll(1, b^, n, err) THEN END
  ELSE
    Report(err, macros^); st := 1
  END;
  cmd := UnixProcesses.NewCommand(vfontedpr^); AddAll(cmd, vfArgs);
  IF ~UnixProcesses.Start(cmd, p, err) THEN Report(err, vfontedpr^); RETURN 127 END;
  k := Status(p);
  IF st = 0 THEN st := k END;
  RETURN st
END Filter;

(* The line's key for sort -df +0 -2: the line to the end of its second
   field (each field its blanks, then what isn't blank), its blanks,
   letters and digits alone, each letter made a capital, as GNU sort
   (with Fedora's multibyte patch) makes them in C.UTF-8 *)
PROCEDURE Key(s: S.String): S.String;
  VAR n, i, j, f: LONGINT; k: S.String; r: Utf8.Rune; ch: CHAR;
BEGIN
  n := 0;
  FOR f := 1 TO 2 DO
    WHILE (s[n] = " ") OR (s[n] = 09X) DO INC(n) END;
    WHILE (s[n] # 0X) & (s[n] # " ") & (s[n] # 09X) DO INC(n) END
  END;
  (* an upper case takes at most 3 bytes where its letter took 2 *)
  NEW(k, 2 * n + 1);
  i := 0; j := 0;
  WHILE i < n DO
    ch := s[i];
    IF ch < 80X THEN
      IF (ch >= "a") & (ch <= "z") THEN k[j] := CAP(ch); INC(j)
      ELSIF (ch = " ") OR (ch = 09X) OR (ch >= "A") & (ch <= "Z")
          OR (ch >= "0") & (ch <= "9") THEN
        k[j] := ch; INC(j)
      END;
      INC(i)
    ELSE
      f := i;
      IF Utf8.Decode(s^, f, r) & (f <= n) THEN
        IF Unicode.IsAlphabetic(r) OR Unicode.IsDigit(r) THEN
          IF Utf8.Encode(Unicode.ToUpper(r), k^, j) THEN END
        END;
        i := f
      ELSE
        (* a byte that begins no character, kept as it is *)
        k[j] := ch; INC(j); INC(i)
      END
    END
  END;
  k[j] := 0X;
  RETURN k
END Key;

PROCEDURE Compare(a-, b-: ARRAY OF CHAR): INTEGER;
  VAR i: LONGINT;
BEGIN
  WHILE (a[i] # 0X) & (a[i] = b[i]) DO INC(i) END;
  IF a[i] = b[i] THEN RETURN 0
  ELSIF a[i] < b[i] THEN RETURN -1
  ELSE RETURN 1
  END
END Compare;

(* Sorts l[lo, hi) by key, keeping equal keys in their order *)
PROCEDURE MergeSort(l, tmp: Lines; lo, hi: LONGINT);
  VAR mid, i, j, k: LONGINT;
BEGIN
  IF hi - lo > 1 THEN
    mid := (lo + hi) DIV 2;
    MergeSort(l, tmp, lo, mid); MergeSort(l, tmp, mid, hi);
    i := lo; j := mid; k := lo;
    WHILE (i < mid) OR (j < hi) DO
      IF (j >= hi) OR (i < mid) & (Compare(l[i].key^, l[j].key^) <= 0) THEN
        tmp[k] := l[i]; INC(i)
      ELSE
        tmp[k] := l[j]; INC(j)
      END;
      INC(k)
    END;
    FOR k := lo TO hi - 1 DO l[k] := tmp[k] END
  END
END MergeSort;

(* The second field of s, the words parted by blanks *)
PROCEDURE SecondField(s: S.String): S.String;
  VAR i, j, f: LONGINT;
BEGIN
  i := 0; j := 0;
  FOR f := 1 TO 2 DO
    i := j;
    WHILE (s[i] = " ") OR (s[i] = 09X) DO INC(i) END;
    j := i;
    WHILE (s[j] # 0X) & (s[j] # " ") & (s[j] # 09X) DO INC(j) END
  END;
  RETURN S.Sub(s^, i, j - i)
END SecondField;

PROCEDURE Named(s: S.String): BOOLEAN;
  VAR f: S.String; i: LONGINT;
BEGIN
  f := SecondField(s);
  FOR i := 0 TO files.n - 1 DO
    IF S.Equal(f^, files.s[i]^) THEN RETURN TRUE END
  END;
  RETURN FALSE
END Named;

(* Adds b[0, n)'s lines to l, those of the files formatted left out if
   drop *)
PROCEDURE AddLines(VAR l: List; b: S.String; n: LONGINT; drop: BOOLEAN);
  VAR i, j: LONGINT; s: S.String;
BEGIN
  WHILE i < n DO
    j := i;
    WHILE (j < n) & (b[j] # 0AX) DO INC(j) END;
    s := S.Sub(b^, i, j - i);
    IF ~drop OR ~Named(s) THEN Add(l, s^) END;
    i := j + 1
  END
END AddLines;

(* Sorts old's lines, then new's, unique by key, into index *)
PROCEDURE WriteIndex(old: S.String; nold: LONGINT; new: S.String; nnew: LONGINT): BOOLEAN;
  VAR all: List; l, tmp: Lines; i, fd: LONGINT; err: UnixErrors.Error;
    nl: ARRAY 1 OF CHAR; ok: BOOLEAN;
BEGIN
  Init(all);
  AddLines(all, old, nold, TRUE); AddLines(all, new, nnew, FALSE);
  NEW(l, all.n + 1); NEW(tmp, all.n + 1);
  FOR i := 0 TO all.n - 1 DO l[i].line := all.s[i]; l[i].key := Key(all.s[i]) END;
  MergeSort(l, tmp, 0, all.n);
  IF ~UnixFiles.OpenWrite(IndexName, {UnixFiles.create, UnixFiles.truncate},
      IndexMode, fd, err) THEN
    Report(err, IndexName); RETURN FALSE
  END;
  ok := TRUE; nl[0] := 0AX;
  FOR i := 0 TO all.n - 1 DO
    IF ok & ((i = 0) OR (Compare(l[i].key^, l[i - 1].key^) # 0)) THEN
      ok := WriteAll(fd, l[i].line^, S.Length(l[i].line^), err)
        & WriteAll(fd, nl, 1, err)
    END
  END;
  IF ~ok THEN Report(err, IndexName) END;
  UnixFiles.Close(fd);
  RETURN ok
END WriteIndex;

(* vfontedpr | troff [| dpost] [| lp] *)
PROCEDURE Pipeline(print: BOOLEAN; lpOpt: S.String): INTEGER;
  VAR cmd: ARRAY 4 OF UnixProcesses.Command; p: ARRAY 4 OF UnixProcesses.Process;
    name: ARRAY 4 OF S.String; n, i, st, k: INTEGER; err: UnixErrors.Error;
    index: BOOLEAN; fd, nold, nnew: LONGINT; old, new: S.String;
BEGIN
  index := UnixFiles.OpenRead(IndexName, {}, fd, err);
  IF index THEN old := ReadAll(fd, nold); UnixFiles.Close(fd) END;
  name[0] := vfontedpr; cmd[0] := UnixProcesses.NewCommand(vfontedpr^);
  AddAll(cmd[0], vfArgs);
  name[1] := troff; cmd[1] := UnixProcesses.NewCommand(troff^);
  IF index THEN
    UnixProcesses.Add(cmd[1], "-rx1"); UnixProcesses.Add(cmd[1], "-t");
    AddAll(cmd[1], troffOpts); UnixProcesses.Add(cmd[1], "-i");
    UnixProcesses.SetError(cmd[1], UnixProcesses.pipe)
  ELSE
    UnixProcesses.Add(cmd[1], "-i"); UnixProcesses.Add(cmd[1], "-t");
    AddAll(cmd[1], troffOpts)
  END;
  UnixProcesses.Add(cmd[1], macros^); UnixProcesses.Add(cmd[1], "-");
  n := 2;
  IF ~tspec THEN
    name[n] := dpost; cmd[n] := UnixProcesses.NewCommand(dpost^);
    AddAll(cmd[n], dpostOpts); INC(n)
  END;
  IF print THEN
    name[n] := lp; cmd[n] := UnixProcesses.NewCommand(lp^);
    UnixProcesses.Add(cmd[n], lpOpt^); INC(n)
  END;
  FOR i := 0 TO n - 1 DO
    IF i > 0 THEN UnixProcesses.SetInputFrom(cmd[i], p[i - 1]) END;
    IF i < n - 1 THEN UnixProcesses.SetOutput(cmd[i], UnixProcesses.pipe) END;
    IF ~UnixProcesses.Start(cmd[i], p[i], err) THEN
      Report(err, name[i]^);
      (* the earlier ones see their output's reader gone *)
      IF i > 0 THEN UnixProcesses.Close(p[i - 1]) END;
      FOR k := 0 TO i - 1 DO st := Status(p[k]) END;
      RETURN 127
    END
  END;
  IF index THEN new := ReadAll(p[1].err, nnew) END;
  st := 0;
  FOR i := 0 TO n - 1 DO
    k := Status(p[i]);
    IF st = 0 THEN st := k END
  END;
  IF index & ~WriteIndex(old, nold, new, nnew) & (st = 0) THEN st := 1 END;
  RETURN st
END Pipeline;

VAR
  k: INTEGER; a, base, lpOpt: S.String; print: BOOLEAN;

BEGIN
  Init(vfArgs); Init(troffOpts); Init(dpostOpts); Init(files);
  printer := S.New("");
  troff := Program("TROFF", RoffData.Command("troff"));
  vfontedpr := Program("VFONTEDPR", S.Concat(RoffData.libexecDir^, "/vfontedpr"));
  macros := Program("TMAC_VGRIND", S.Concat(RoffData.macDir^, "/vgrind"));
  dpost := RoffData.Command("dpost");
  lp := Program("LP", S.New("lp"));
  k := Options();
  WHILE k < RoffArgs.count DO
    a := RoffArgs.Get(k); Add(vfArgs, a^); Add(files, a^); INC(k)
  END;
  IF filter & (twospec OR pspec) THEN Fail("option -f is incompatible with -2 and -P", "", "") END;
  IF filter & tspec THEN Fail("option -f is incompatible with -t", "", "") END;
  IF tspec & (twospec OR pspec) THEN Fail("option -t is incompatible with -2 and -P", "", "") END;
  IF filter THEN RoffDiag.Exit(Filter()) END;
  print := FALSE; lpOpt := NIL;
  IF ~tspec THEN
    IF printer[0] # 0X THEN print := TRUE
    ELSIF UnixTerminals.IsTerminal(1) THEN
      printer := DefaultPrinter();
      print := (printer # NIL) & (printer[0] # 0X)
    END
  END;
  IF print THEN
    base := S.Basename(lp^);
    IF S.Equal(base^, "lp") THEN lpOpt := S.Concat("-d", printer^)
    ELSIF S.Equal(base^, "lpr") THEN lpOpt := S.Concat("-P", printer^)
    ELSE Fail("unknown print program ", lp^, "")
    END
  END;
  RoffDiag.Exit(Pipeline(print, lpOpt))
END vgrind.
