MODULE TroffCmd;
(*
 * CDDL HEADER START
 *
 * The contents of this file are subject to the terms of the
 * Common Development and Distribution License, Version 1.0 only
 * (the "License").  You may not use this file except in compliance
 * with the License.
 *
 * You can obtain a copy of the license at usr/src/OPENSOLARIS.LICENSE
 * or http://www.opensolaris.org/os/licensing.
 * See the License for the specific language governing permissions
 * and limitations under the License.
 *
 * When distributing Covered Code, include this CDDL HEADER in each
 * file and include the License file at usr/src/OPENSOLARIS.LICENSE.
 * If applicable, add the following below this CDDL HEADER, with the
 * fields enclosed by brackets "[]" replaced with your own identifying
 * information: Portions Copyright [yyyy] [name of copyright owner]
 *
 * CDDL HEADER END
 *)
(*
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n1.c	1.25	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n1.c	1.144 (gritter) 8/19/08
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
 *)
(*
 * University Copyright- Copyright (c) 1982, 1986, 1988
 * The Regents of the University of California
 * All Rights Reserved
 *
 * University Acknowledgment- Portions of this document are derived from
 * software developed by the University of California, Berkeley, and its
 * contributors.
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffCmd: the command, troff's and (Phase 9.1, chunk 5) nroff's,
   whose main modules, troff and nroff, only call Main (PLAN.md,
   Phase 9.1, #2b). From n1.c: main's options, tryfile, ctoi, getpn,
   init2's registers and cvtime. CDDL, as they are.

   The options are read as the C reads them, up to the first argument
   that doesn't begin with "-", or "-" alone, which is then the first
   file. An error in them exits at once, before any output: the C's
   done(02) with nothing begun is done3's exit(2).

   Where poroff differs, as the user chose (PLAN.md, Phase 7.7,
   chunk 5; docs/user/differences.md):
   - -V prints poroff's version.
   - -m's "Cannot find library" has no blank line after it.
   - -rN and -dN, a name of one character and nothing after it, set
     the register or string to nothing, as groff does, rather than
     saying "wrong options".
   - No signal is caught (pounix can't yet), so SIGHUP, SIGINT, SIGPIPE
     and SIGTERM end troff as they end any program, where the C exits
     with status 1.
   - -a doesn't make the terminal refuse messages (mesg).
   - A -m that isn't found under TROFFMACS leaves the list of macro
     files with no entry after the ones found, where the C leaves
     entries it never set, which it reads (decision 11). *)

IMPORT Platform, Calendar, Clocks, Instants, TimeZones,
  RoffOut, RoffDiag, RoffArgs, RoffData, RoffVersion,
  S := RoffStrings,
  UnixFiles, UnixErrors,
  I := TroffInput, Msg := TroffMsg, R := TroffRegs, E := TroffEnv,
  T := TroffMain, F := TroffFonts, W := TroffWidth, O := TroffOut,
  Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph,
  Pg := TroffPage, G := TroffGlyphs, FR := TroffFontReqs,
  Lg := TroffLig, Dr := TroffDraw, Dv := TroffDevice, K := TroffKern,
  Lt := TroffLetter, Pa := TroffPara, CR := TroffCharReqs, FQ := TroffFileReqs,
  Ts := TroffTypeset, Terminal := TroffTerminal, Pic := TroffPic;

CONST
  TroffVersion = "poroff troff, ";  (* and RoffVersion.Version *)
  NroffVersion = "poroff nroff, ";

TYPE
  String = S.String;
  Strings = POINTER TO ARRAY OF String;

VAR
  nroff: BOOLEAN;  (* the terminal device: the C's NROFF *)
  devname, fontdir: String;  (* fontdir nroff's termtab *)
  hflg, eqflg: BOOLEAN;  (* nroff's -h and -e *)
  mfiles: Strings;  (* -m's files, mflg of them *)
  mflg, nmfi: INTEGER;  (* the -m options, and the files found *)
  pnlist: ARRAY L.NPN OF INTEGER;  (* -o's list *)
  pnp: INTEGER;  (* where getpn writes next *)
  pages: BOOLEAN;  (* -o gave a list *)

PROCEDURE Error(s-: ARRAY OF CHAR);
BEGIN
  Msg.Error(s)
END Error;

PROCEDURE Error2(s-, t-: ARRAY OF CHAR);
BEGIN
  Msg.Begin; RoffDiag.String(s); RoffDiag.String(t); Msg.End
END Error2;

(* ctoi: the number at the start of s, after spaces; 0 if none *)
PROCEDURE Ctoi(s-: ARRAY OF CHAR; k: INTEGER): INTEGER;
VAR n: INTEGER;
BEGIN
  WHILE s[k] = " " DO INC(k) END;
  n := 0;
  WHILE (s[k] >= "0") & (s[k] <= "9") DO
    n := 10 * n + ORD(s[k]) - ORD("0"); INC(k)
  END;
  RETURN n
END Ctoi;

(* strtol(s + k, NULL, 10), as -x reads its number: spaces, a sign,
   digits; 0 if none *)
PROCEDURE Strtol(s-: ARRAY OF CHAR; k: INTEGER): INTEGER;
VAR n: INTEGER; neg: BOOLEAN;
BEGIN
  WHILE (s[k] = " ") OR (s[k] >= 9X) & (s[k] <= 0DX) DO INC(k) END;
  neg := s[k] = "-";
  IF (s[k] = "-") OR (s[k] = "+") THEN INC(k) END;
  n := 0;
  WHILE (s[k] >= "0") & (s[k] <= "9") DO
    n := 10 * n + ORD(s[k]) - ORD("0"); INC(k)
  END;
  IF neg THEN n := -n END;
  RETURN n
END Strtol;

(* Whether path can be opened for reading: tryfile's access(path, 4) *)
PROCEDURE Readable(path-: ARRAY OF CHAR): BOOLEAN;
VAR fd: LONGINT; err: UnixErrors.Error;
BEGIN
  IF UnixFiles.OpenRead(path, {}, fd, err) THEN
    UnixFiles.Close(fd); RETURN TRUE
  END;
  RETURN FALSE
END Readable;

(* tryfile: the macro file pat followed by fn, kept as -m's file at
   idx; TRUE if it can be read *)
PROCEDURE TryFile(pat-, fn-: ARRAY OF CHAR; idx: INTEGER): BOOLEAN;
BEGIN
  mfiles[idx] := S.Concat(pat, fn);
  RETURN Readable(mfiles[idx]^)
END TryFile;

(* -m and -c: the macro file named from arg[2] on. Its place in mfiles
   is grown for each -m, and set to "" until a file is found for it. *)
PROCEDURE MacroFile(arg-: ARRAY OF CHAR);
VAR t: Strings; k: INTEGER; env, name, dir, tmac: String;
BEGIN
  IF mflg = LEN(mfiles^) THEN
    NEW(t, 2 * mflg);
    FOR k := 0 TO mflg - 1 DO t[k] := mfiles[k] END;
    mfiles := t
  END;
  mfiles[mflg] := S.New(""); INC(mflg);
  IF arg[2] = 0X THEN
    Error("No library provided with -m"); RoffDiag.Exit(2)
  END;
  name := S.Sub(arg, 2, S.Length(arg) - 2);
  env := RoffArgs.Getenv("TROFFMACS");
  IF env # NIL THEN
    (* a file not found here is still read, and can't be opened then *)
    IF TryFile(env^, name^, nmfi) THEN INC(nmfi) END
  ELSE
    dir := S.Concat(RoffData.macDir^, "/");
    tmac := S.Concat(RoffData.macDir^, "/tmac.");
    IF TryFile(dir^, name^, nmfi) OR TryFile(tmac^, name^, nmfi) THEN
      INC(nmfi)
    ELSE
      Error2("Cannot find library ", arg); RoffDiag.Exit(2)
    END
  END
END MacroFile;

(* getpn: -o's list from s[2] on, written from pnp on: a number for
   each page or page range's end, negative for a range's beginning,
   9999 for a range open at its end *)
PROCEDURE GetPn(s-: ARRAY OF CHAR);
VAR k, n: INTEGER; neg: BOOLEAN;
BEGIN
  k := 2;
  IF s[k] = 0X THEN RETURN END;
  neg := FALSE;
  WHILE s[k] # 0X DO
    IF (s[k] = "+") OR (s[k] = ",") THEN INC(k)
    ELSIF s[k] = "-" THEN neg := TRUE; INC(k)
    ELSE
      n := 0;
      IF (s[k] >= "0") & (s[k] <= "9") THEN
        REPEAT
          n := 10 * n + ORD(s[k]) - ORD("0"); INC(k)
        UNTIL (s[k] < "0") OR (s[k] > "9")
      ELSE
        n := 9999; INC(k)
      END;
      IF neg THEN pnlist[pnp] := -n ELSE pnlist[pnp] := n END;
      INC(pnp);
      neg := FALSE;
      IF pnp >= L.NPN - 2 THEN
        Error("too many page numbers"); RoffDiag.Exit(253)  (* done3(-3) *)
      END
    END
  END;
  IF neg THEN pnlist[pnp] := -9999; INC(pnp) END;
  pnlist[pnp] := L.PnEnd;
  (* the C's chkpn then moves its pointer past the first number, where
     another -o writes on *)
  IF pnlist[0] # L.PnEnd THEN pnp := 1 ELSE pnp := 0 END;
  pages := TRUE
END GetPn;

(* -r and -d: a register or string set before the input is read, by a
   line put before it. "-rname=value" sets a name of any length;
   otherwise the name is the first character. *)
PROCEDURE Define(arg-: ARRAY OF CHAR);
VAR k, n: INTEGER; nr: BOOLEAN; s: String;
BEGIN
  n := SHORT(S.Length(arg));
  nr := arg[1] = "r";
  IF n < 3 THEN Error("wrong options"); RETURN END;
  k := 3;
  WHILE (k < n) & (arg[k] # "=") DO INC(k) END;
  IF k < n THEN
    I.Start(".do ");
    IF nr THEN I.Start("nr ") ELSE I.Start("ds ") END;
    s := S.Sub(arg, 2, k - 2); I.Start(s^); I.Start(" ");
    IF ~nr THEN I.Start(22X) END;
    s := S.Sub(arg, k + 1, n - k - 1); I.Start(s^)
  ELSE
    IF nr THEN I.Start(".nr ") ELSE I.Start(".ds ") END;
    s := S.Sub(arg, 2, 1); I.Start(s^); I.Start(" ");
    IF ~nr THEN I.Start(22X) END;
    s := S.Sub(arg, 3, n - 3); I.Start(s^)
  END;
  I.Start(0AX)
END Define;

(* An option neither device knows, or the other device's, which ends
   the command at once *)
PROCEDURE Unknown(a-: ARRAY OF CHAR);
BEGIN
  Error2("unknown option ", a); RoffDiag.Exit(2)
END Unknown;

(* The options, from argument 1 on; the index of the first file *)
PROCEDURE Options(): INTEGER;
VAR k, bd: INTEGER; a: String;
BEGIN
  k := 1;
  LOOP
    IF k >= RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(k);
    IF a[0] # "-" THEN EXIT END;
    CASE a[1] OF
    | "F":
      IF a[2] # 0X THEN fontdir := S.Sub(a^, 2, S.Length(a^) - 2)
      ELSE
        INC(k);
        IF k < RoffArgs.count THEN fontdir := RoffArgs.Get(k)
        ELSE Error("missing the font directory")
        END
      END
    | 0X: EXIT
    | "i": I.stdi := TRUE
    | "q":
      IF nroff THEN I.quiet := TRUE; Terminal.SaveTty
      ELSE Error("-q option ignored in troff")
      END
    | "n": L.npn := Ctoi(a^, 2)
    | "u":
      bd := Ctoi(a^, 2);
      IF (bd < 0) OR (bd > 50) THEN bd := 0 END;
      IF nroff THEN Terminal.initbd := bd ELSE F.initbd := bd END
    | "s":
      L.stop := Ctoi(a^, 2);
      IF L.stop = 0 THEN L.stop := 1 END
    | "t":  (* ptid = 1: standard output, which it is already *)
    | "r", "d": Define(a^)
    | "c", "m": MacroFile(a^)
    | "o": GetPn(a^)
    | "T":
      devname := S.Sub(a^, 2, S.Length(a^) - 2);
      INC(Dv.dotT)
    | "x":
      IF a[2] # 0X THEN I.xflag := Strtol(a^, 2) ELSE I.xflag := 2 END
    | "X": I.xflag := 0
    | "z":
      O.noOut := TRUE;
      IF ~nroff THEN O.ascii := TRUE; L.nofeed := TRUE END
    | "a", "f", "h", "e":
      IF nroff & (a[1] = "h") THEN hflg := TRUE
      ELSIF nroff & (a[1] = "e") THEN eqflg := TRUE
      ELSIF ~nroff & (a[1] = "a") THEN O.ascii := TRUE; L.nofeed := TRUE
      ELSIF ~nroff & (a[1] = "f") THEN L.nofeed := TRUE
      ELSE Unknown(a^)
      END
    | "#": Error("DEBUG not enabled")
    | "V":
      IF nroff THEN RoffOut.String(NroffVersion)
      ELSE RoffOut.String(TroffVersion)
      END;
      RoffOut.String(RoffVersion.Version);
      RoffOut.Ln; RoffOut.Flush;
      RoffDiag.Exit(0)
    ELSE Unknown(a^)
    END;
    INC(k)
  END;
  RETURN k
END Options;

(* cvtime: the date's registers, local time *)
PROCEDURE Date;
VAR t: Instants.Instant; d: Calendar.OffsetDateTime;

  PROCEDURE Set(k: INTEGER; v: LONGINT);
  VAR r: R.Reg;
  BEGIN
    r := R.Get(k); r.val := SHORT(v)
  END Set;

BEGIN
  Clocks.Now(t);
  TimeZones.ToLocal(TimeZones.Local(), t, d);
  Set(R.DY, d.day);
  Set(R.DW, Calendar.DayOfWeek(d) MOD 7 + 1);  (* tm_wday + 1: Sunday 1 *)
  Set(R.YR, d.year - 1900);
  Set(R.MO, d.month);
  R.SetNr("hours", SHORT(d.hour), 0);
  R.SetNr("minutes", SHORT(d.minute), 0);
  R.SetNr("seconds", SHORT(d.second), 0);
  R.SetNr("year", SHORT(d.year), 0)
END Date;

(* Main: run the command, with the arguments the program has, on the
   terminal (nroff) or the typesetter (troff) *)
PROCEDURE Main*(terminal: BOOLEAN);
VAR k, status: INTEGER; a: String; pid: R.Reg;
BEGIN
  nroff := terminal;
  a := RoffArgs.Get(0); RoffDiag.SetName(a^);
  devname := RoffArgs.Getenv("TYPESETTER");
  IF nroff THEN
    IF devname = NIL THEN devname := S.New("37") END;
    fontdir := S.Concat(RoffData.tabDir^, "/tab.")
  ELSE
    IF devname = NIL THEN devname := S.New("ps") END;
    fontdir := RoffData.fontDir
  END;
  hflg := FALSE; eqflg := FALSE;
  NEW(mfiles, 4); mflg := 0; nmfi := 0;
  pnp := 0; pages := FALSE;
  k := Options();
  WHILE k < RoffArgs.count DO
    a := RoffArgs.Get(k); I.AddFile(a^); INC(k)
  END;
  FOR k := 0 TO mflg - 1 DO I.AddMacroFile(mfiles[k]^) END;
  (* init2 *)
  I.Init(devname^);
  IF nroff THEN
    (* the requests nroff shares with troff's modules, and then the
       terminal's own, among them the ones that do nothing there *)
    FR.Init; FQ.Init; Lt.Init; Pa.Init;
    Terminal.hflg := hflg;
    (* the locale is UTF-8, whatever it is called (decision 3), so
       -Tlocale reads tab.utf8, and multi_locale is set *)
    status := Terminal.Init(fontdir^, devname^, TRUE, TRUE, eqflg);
    IF status # 0 THEN RoffDiag.Exit(status) END;
    Dr.Init; Dv.Init;
    O.Init; Terminal.InitOutput; Pic.Init
  ELSE
    Ts.Init;
    IF ~W.Init(fontdir, devname^) THEN RoffDiag.Exit(1) END;
    Lg.Init; Dr.Init; Dv.Init;
    O.Init; Dt.Init
  END;
  L.Init; Fi.Init; Tb.Init; Hy.Init; Pg.Init;
  IF ~nroff THEN G.Init; FR.Init; K.Init END;
  CR.Init;
  IF ~nroff THEN FQ.Init; Lt.Init; Pa.Init ELSE Terminal.SetDummies END;
  IF pages THEN L.SetPages(pnlist) END;
  Date;
  R.SetNr(".g", I.gflag, 0);
  pid := R.Get(R.PID); pid.val := Platform.PID;
  E.Start;  (* the environments made from env, as init2 does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Main;

END TroffCmd.
