MODULE TroffInput;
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
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n3.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n3.c	1.181 (gritter) 10/23/09
 *)
(*
 * Changes Copyright (c) 2014 Steffen Nurpmeso
 *)
(*
 * Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n9.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n9.c	1.78 (gritter) 10/23/09
 *)
(*
 * Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n2.c	1.9	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n2.c	1.47 (gritter) 5/25/08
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
(* TroffInput: troff's input, the characters it reads and where from.
   From n1.c: getch0, getch (but its escapes), pushback, cpushback,
   nextfile, popf, flushi, getach, getxch, getname, sopso, caseso,
   caself, casenx, casepso, caserecursionlimit, setrpt, rgetach,
   getrq2, getrq, control (but collecting the arguments), verrprint's
   line and file, init2's start, mainloop's setjmp; n2.c: done, done1,
   done2, done3, edone (but what they do to the output); n3.c: skip,
   popi, pushi, macframe, _getsn, getsn, stackdump, mgetach, maybemore,
   getls, and rbf's end of a text; n9.c: illseq, nodelim, missing; and
   n4.c's _findr's use of the frames' registers. CDDL, as they are.

   Characters come, in this order, from the pushback, from a text being
   read (a macro, a string: the C's ip, here a TroffMacros.Reader), or
   from the file being read. Pushing a text makes a frame, and reaching
   its end pops it (pushi, popi). A .so pushes the file being read on
   a stack of NSO, with where it was and the text it was reading, and
   the file's end pops it (sopso, popf); here each file stays open
   while it is on the stack, where the C seeks back to where it was.

   A file's bytes are read as UTF-8 as getch0 reads them with mbrtowc
   in a UTF-8 locale under glibc (Utf8): a bad sequence gives a message
   naming its first byte, and its last byte goes on, less its top bit.

   troff begins by reading the lines Init is given (-r, -d, ".ds .T")
   twice: they are pushed back, and also left as what the first file's
   read begins with, unless there is a -m (PLAN.md, Phase 7.3).

   What troff does with the characters is above this module: the
   escapes, fields, \b, the characters .char defines, the end of the
   input, are hooks the layers above set.

   Where the C longjmps back to mainloop (done, done1, edone) or exits
   (done3), abandoned is set instead: every read then gives a newline,
   so every loop reading the input ends, and whoever called EndInput
   (done), EndLastPage (done1), EndOutput (done2), Exit (done3) or
   AbortInput (edone) returns at once, as must whatever called it, as
   every input loop does when it sees abandoned. The main
   loop, seeing abandoned, calls Resume, its setjmp: troff goes on if it
   gives TRUE, and exits with error if FALSE (done3's exit, exiting).
   Once abandoned, none of them does anything until Resume: in the C, the
   longjmp left no one to call it. *)

IMPORT SYSTEM, RoffDiag, RoffInput, RoffStrings, UnixErrors, UnixFiles,
  UnixProcesses,
  TroffChars,
  TroffMsg, TroffNames, TroffRegs, TroffMacros, TroffEnv;

CONST
  NSO* = 5;  (* the files .so may nest *)
  Loop* = -4;  (* the name of a loop's frame: LOOP *)
  (* a frame's loopf *)
  LoopFree* = 0;  LoopNext* = 1;  LoopEval* = 2;
  (* the flags of a frame: TroffRegs's *)
  FlagString = 1;  FlagDiversion* = 3;  FlagParagraph* = 5;

  (* what gchtab marks, as a SET's elements: Special for the 001 of
     _gchtab (\b, newline, RPT, FLSS, f), and the C's bits *)
  Special = 0;  TabBit* = 1;  LdrBit* = 2;  FcBit* = 3;  LgBit* = 4;
  ChBit* = 5;
  NChars = 1024;  (* gchtab's first size: morechars(1)'s NCHARS *)

  NC = 1024;  (* the longest name maybemore and getls take *)

  (* what Utf8 gives *)
  Utf8More* = 0;  (* the sequence goes on: mbrtowc's -2 *)
  Utf8Wide* = 1;  (* a character, in wc *)
  Utf8Bad* = 2;  (* a bad sequence, its first byte in wc *)
  Utf8Byte* = 3;  (* a byte below 80H, alone *)

  Nl = 10;

  MaxRecursionDepth = 512;  (* control's limit on the frames, at first *)
  (* what runs .pso's command: the C's SHELL is /bin/sh, run as "sh";
     here sh is found on PATH, so that $0 is "sh" as there (the user
     chose #1b, PLAN.md, Phase 7.3, chunk 5) *)
  Shell = "sh";

TYPE
  Tchar = TroffChars.Tchar;
  String = RoffStrings.String;
  Tchars* = POINTER TO ARRAY OF Tchar;
  Argv* = POINTER TO ARRAY OF Tchars;  (* a frame's arguments, each
    ended by a 0: the C's argt and argsp *)
  Sets = POINTER TO ARRAY OF SET;
  Strings = POINTER TO ARRAY OF String;

  (* a frame of the input: struct s. Its arguments are collect's
     (TroffCopy). *)
  Frame* = POINTER TO FrameDesc;
  FrameDesc* = RECORD
    nargs*: INTEGER;
    argv*: Argv;  (* argv[0..nargs-1], or NIL *)
    pframe-: Frame;  (* the frame below *)
    pip: TroffMacros.Reader;  (* what the frame below was reading *)
    ppendt: INTEGER;  (* and its pendt *)
    pch: Tchar;  (* and its ch *)
    lastpbp: INTEGER;  (* the pushback that is the frame below's *)
    mname-: INTEGER;  (* the name of what is read, or Loop *)
    frameCnt-, tailCnt-: INTEGER;  (* frames below, and less those a
      tail call has merged *)
    contp-: TroffMacros.Macro;  (* the macro read, or NIL *)
    regs: TroffRegs.Table;  (* local registers, or NIL *)
    macros: TroffMacros.Table;  (* local macros, or NIL *)
    loopf*: SET;
    flags-: SET
  END;

  (* the bytes of a UTF-8 sequence not yet ended: mbbuf1 *)
  Utf8State* = RECORD
    b: ARRAY 8 OF INTEGER;
    n: INTEGER
  END;

  Hook* = PROCEDURE;

VAR
  (* what reads *)
  ch*: Tchar;  (* a character read ahead, read next *)
  nlflg*: BOOLEAN;  (* the line's newline was read *)
  tailflg*: BOOLEAN;  (* and it ended a tail call *)
  copyf*: INTEGER;  (* copy mode *)
  raw*: INTEGER;  (* every byte as it is *)
  init*: BOOLEAN;  (* 0s are kept, as at the start *)
  app*: BOOLEAN;  (* a text's end stays, being appended to *)
  lgf*: INTEGER;  (* reading a name: no .char characters *)
  charf*, bol*: BOOLEAN;  (* no .char characters: in one, at the line's
    beginning *)
  escAtBol*: BOOLEAN;  (* getch took an escape (TroffEscapes' Other) at
    the line's beginning: under groff's ways the line is text, not a
    request, as groff reads it (Phase 15.3, #3b) *)
  noschr*: INTEGER;  (* nor after a request's name, or in a number: a
    count, as nested expressions add to it *)
  argdelim*: INTEGER;  (* nor this delimiter, if # 0 *)
  nflush*: BOOLEAN;  (* flushi does nothing *)
  donef*: INTEGER;  (* the input is done with: 1, or -1 while .em's
    macro or the last page's traps are read *)
  ndone*: BOOLEAN;  (* the last page is being ended *)
  lastByte: INTEGER;  (* the last byte FileByte gave *)
  inputEnded: BOOLEAN;  (* the files are at their end, and a newline
    has been given for their unterminated last line *)
  abandoned*: BOOLEAN;  (* the C would longjmp or exit: see above *)
  exiting-: BOOLEAN;  (* and exit: Exit *)
  landing*: Frame;  (* or, if not NIL, the paragraph's frame Popi came
    down to: the C's longjmp to the frame's jmp, where parfmt's pbreak
    ran a main loop for a trap's macro (TroffMain.RunIn) *)
  error*: INTEGER;  (* troff's exit status: what EndInput and the like
    are given, or'd *)
  em*: INTEGER;  (* .em's macro, 0 for none *)
  maxRecursionDepth*, maxTailDepth*: INTEGER;  (* control's limits on
    the frames, and on them less tail calls: .recursionlimit's *)
  xflag*, gflag*: INTEGER;  (* -x, the extensions; groff's ways *)
  fc*, tabch*, ldrch*: INTEGER;  (* the field, tab and leader characters *)
  flss*: Tchar;  (* the last FLSS's character, if filling: flss *)
  stdi*: BOOLEAN;  (* -i: standard input after the files *)
  tty*: INTEGER;  (* .rd's input: 1 while it is read, and then the
    newlines in a row read last, plus 1: tty *)

  (* where from *)
  pbbuf: Tchars;
  pbp-, lastpbp-: INTEGER;
  ip: TroffMacros.Reader;
  frame-, stk-: Frame;  (* the frame being read, and the first *)
  nxf*: Frame;  (* the next frame, where collect puts the arguments *)
  dec: Utf8State;
  ttyDec: Utf8State;  (* .rd's sequence not yet ended: rdtty's mbbuf1 *)
  ibuf: String;  (* the lines troff begins with *)
  ibufp, eibuf: INTEGER;
  xbufp, xeibuf: INTEGER;  (* ibufp and eibuf, kept by a .so from
    standard input: xbuf *)
  nx: INTEGER;  (* go to the next file *)
  nfo: INTEGER;  (* the files opened, -m's less *)
  mfiles: Strings;  (* -m's files, and .nx's *)
  mflg, nmfi: INTEGER;  (* -m's given, and those read *)
  files: Strings;  (* the files given *)
  nfiles, argp: INTEGER;
  ifile: RoffInput.Reader;  (* the file being read; NIL: standard input *)
  stdin: RoffInput.Reader;
  ifi-: INTEGER;  (* the .so's being read *)
  cfname: ARRAY NSO + 1 OF String;  (* each one's name *)
  cfline: ARRAY NSO + 1 OF INTEGER;  (* the line it was at *)
  ifl: ARRAY NSO + 1 OF RoffInput.Reader;  (* the file *)
  ipl: ARRAY NSO + 1 OF TroffMacros.Reader;  (* the text being read *)
  cfpid: ARRAY NSO + 1 OF UnixProcesses.Process;  (* a .pso's process,
    or NIL *)
  gchtab: Sets;  (* what getch looks at *)
  nextf-: String;  (* the name getname read *)
  ifilt: ARRAY 32 OF INTEGER;

  (* the layers above *)
  (* what EndInput, EndLastPage and EndOutput do to the output, in
     their order: each may leave abandoned set, and then they go no
     further *)
  doneBegin*: Hook;  (* EndInput's start: dl and ds 0; a page begun with
    no line yet broken (pgchars, donep) *)
  doneWords*: Hook;  (* dip back to d, wbt's and getword(1)'s word,
    pendnf 0 *)
  doneBreak*: Hook;  (* tbreak, unless ejf *)
  eject*: Hook;  (* eject(0), nflush set *)
  nextPage*: PROCEDURE (): BOOLEAN;  (* EndLastPage's: if NL # 0, trap 0 and
    eject, and TRUE: the main loop goes on *)
  trailer*: PROCEDURE (): BOOLEAN;  (* EndLastPage's: ptlead and flusho, and
    FALSE, if nofeed; else pttrailer, and TRUE: EndOutput
    follows *)
  stop*: Hook;  (* EndOutput's: ptlead, ptstop unless ascii, flusho *)
  quiet*: BOOLEAN;  (* nroff's -q: .rd rings the bell alone, unechoed *)
  echo*: PROCEDURE (on: BOOLEAN);  (* the terminal's echo_on and
    echo_off, for -q *)
  escape*: PROCEDURE (VAR i: Tchar): BOOLEAN;  (* the escape after the
    escape character, as getch's ge: FALSE to read on, or TRUE and the
    character in i *)
  setfield*: PROCEDURE (k: INTEGER): Tchar;  (* a field, tab or leader *)
  backspace*: PROCEDURE (): Tchar;  (* \b's motion *)
  charDefined*: PROCEDURE (k: INTEGER): BOOLEAN;  (* .char's: chartab *)
  ligature*: PROCEDURE (VAR i: Tchar): BOOLEAN;  (* for a character
    marked LgBit: FALSE if .lg is off; else TRUE, with i what getlg
    makes of it *)
  setchar*: PROCEDURE (i: Tchar): Tchar;
  setuc0*: PROCEDURE (k: INTEGER): Tchar;  (* a character above 7FH *)
  ejectWait*: PROCEDURE (tailCnt: INTEGER): BOOLEAN;  (* TRUE if a text's
    end waits for the page's end: ejf, ejl and dip *)
  hatoi*: PROCEDURE (): INTEGER;  (* a number, for .lf *)
  collect*: Hook;  (* a macro's arguments, into nxf *)
  realpage*: PROCEDURE (): INTEGER;  (* for messages under -x *)

(* The line register, \n(.c: numtab[CD] *)
PROCEDURE GetCD(): INTEGER;
VAR r: TroffRegs.Reg;
BEGIN
  r := TroffRegs.Get(TroffRegs.CD);
  RETURN r.val
END GetCD;

PROCEDURE SetCD(n: INTEGER);
VAR r: TroffRegs.Reg;
BEGIN
  r := TroffRegs.Get(TroffRegs.CD); r.val := n
END SetCD;

(* The end *)

PROCEDURE Or(x: INTEGER);
BEGIN
  error := SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, error) + SYSTEM.VAL(SET, x))
END Or;

(* Exit, the C's done3: troff exits, with error *)
PROCEDURE Exit*(x: INTEGER);
BEGIN
  IF abandoned THEN RETURN END;
  Or(x);
  exiting := TRUE; abandoned := TRUE
END Exit;

(* EndOutput, the C's done2: the output's end, then Exit *)
PROCEDURE EndOutput*(x: INTEGER);
BEGIN
  IF abandoned THEN RETURN END;
  IF stop # NIL THEN stop; IF abandoned THEN RETURN END END;
  Exit(x)
END EndOutput;

(* EndLastPage, the C's done1: the last page's end; or a page begun
   is ended first, and the main loop goes on *)
PROCEDURE EndLastPage*(x: INTEGER);
BEGIN
  IF abandoned THEN RETURN END;
  Or(x);
  IF nextPage # NIL THEN
    IF nextPage() THEN abandoned := TRUE END;
    IF abandoned THEN RETURN END
  END;
  IF (trailer # NIL) & trailer() THEN EndOutput(0) ELSE Exit(0) END
END EndLastPage;

(* Calls h, if there is one; TRUE if then abandoned *)
PROCEDURE Call(h: Hook): BOOLEAN;
BEGIN
  IF h # NIL THEN h END;
  RETURN abandoned
END Call;

PROCEDURE ^ Control*(a: INTEGER; b: BOOLEAN): BOOLEAN;
PROCEDURE ^ NewFrame*(): Frame;

(* EndInput, the C's done: the input is done with. .em's macro is
   read first, if there is one; the first time, what is left of the
   page is ended, and the main loop goes on, reading nothing but what
   may be pushed back (frame is stk); the next, EndLastPage ends the
   last page. *)
PROCEDURE EndInput*(x: INTEGER);
VAR i: INTEGER;
BEGIN
  IF abandoned THEN RETURN END;
  Or(x);
  app := FALSE; lgf := 0;
  IF Call(doneBegin) THEN RETURN END;
  i := em;
  IF i # 0 THEN
    donef := -1; em := 0;
    IF Control(i, FALSE) THEN abandoned := TRUE END;
    IF abandoned THEN RETURN END
  END;
  IF nfo = 0 THEN Exit(0); RETURN END;
  mflg := 0;
  IF Call(doneWords) THEN RETURN END;
  IF donef = 1 THEN EndLastPage(0); RETURN END;
  donef := 1;
  TroffMacros.Stop(ip); frame := stk; nxf := NewFrame();
  IF Call(doneBreak) THEN RETURN END;
  nflush := TRUE;
  IF Call(eject) THEN RETURN END;
  abandoned := TRUE
END EndInput;

(* AbortInput, the C's edone: the whole input stack dropped, from
   wherever the input was, then EndInput *)
PROCEDURE AbortInput*(x: INTEGER);
BEGIN
  IF abandoned THEN RETURN END;
  frame := stk; nxf := NewFrame(); TroffMacros.Stop(ip);
  EndInput(x)
END AbortInput;

(* .ex: EndInput, as a request *)
PROCEDURE CaseEx*;
BEGIN
  EndInput(0)
END CaseEx;

(* mainloop's setjmp, where the C's longjmp lands: TRUE if troff goes
   on reading, abandoned cleared, or FALSE if it exits (exiting), with
   error *)
PROCEDURE Resume*(): BOOLEAN;
BEGIN
  IF exiting THEN RETURN FALSE END;
  abandoned := FALSE;
  RETURN TRUE
END Resume;

(* Messages *)

(* illseq: wc a byte ignored, or with first, a bad sequence's first byte,
   or with name, a byte that ends a name *)
PROCEDURE IllSeq*(wc: INTEGER; first, name: BOOLEAN);
BEGIN
  IF TroffMsg.Warns(TroffMsg.WarnInput) THEN
    TroffMsg.Begin;
    IF name THEN
      RoffDiag.String("non-ASCII input byte 0x"); RoffDiag.Hex(wc, 0);
      RoffDiag.String(" terminates name")
    ELSIF first THEN
      RoffDiag.String("illegal byte sequence at '\"); RoffDiag.Octal(wc, 0);
      RoffDiag.String("' in input")
    ELSE
      RoffDiag.String("ignoring '\"); RoffDiag.Octal(wc, 0);
      RoffDiag.String("' in input")
    END;
    TroffMsg.End
  END
END IllSeq;

PROCEDURE NoDelim*(delim: INTEGER);
BEGIN
  IF TroffMsg.Warns(TroffMsg.WarnDelim) THEN
    TroffMsg.Begin; RoffDiag.Char(CHR(delim MOD 256));
    RoffDiag.String(" delimiter missing"); TroffMsg.End
  END
END NoDelim;

PROCEDURE Missing*;
VAR n: String;
BEGIN
  IF TroffMsg.Warns(TroffMsg.WarnMissing) THEN
    TroffMsg.Begin;
    IF TroffNames.lastrq # 0 THEN
      n := TroffNames.Name(TroffNames.lastrq); RoffDiag.String(n^);
      RoffDiag.String(": ")
    END;
    RoffDiag.String("missing argument"); TroffMsg.End
  END
END Missing;

(* verrprint's line, file and page *)
PROCEDURE Where;
VAR n: INTEGER;
BEGIN
  n := GetCD();
  IF n > 0 THEN
    IF ~nlflg & (frame = stk) THEN INC(n) END;
    RoffDiag.String("; line "); RoffDiag.Int(n);
    RoffDiag.String(", file ");
    IF cfname[ifi] # NIL THEN RoffDiag.String(cfname[ifi]^) END
  END;
  IF (xflag # 0) & (realpage # NIL) THEN
    n := realpage();
    IF n # 0 THEN RoffDiag.String("; page "); RoffDiag.Int(n) END
  END
END Where;

(* stackdump *)
PROCEDURE StackDump;
VAR p: Frame; n: String;
BEGIN
  IF frame # stk THEN
    RoffDiag.Start;
    p := frame;
    WHILE p # stk DO
      IF p.mname # Loop THEN
        n := TroffNames.Name(p.mname); RoffDiag.String(n^);
        RoffDiag.Char(" ")
      END;
      p := p.pframe
    END;
    RoffDiag.Ln; RoffDiag.End
  END
END StackDump;

(* UTF-8 *)

PROCEDURE ResetUtf8*(VAR d: Utf8State);
BEGIN
  d.n := 0
END ResetUtf8;

(* The byte b, added to the bytes in d, as mbrtowc takes them in glibc's
   UTF-8 (gconv's): a lead byte, C2H to FDH, says how many bytes the
   sequence has, and each after it must be 80H to BFH; a sequence not
   yet ended is not judged, but when it ends, an overlong form or a
   surrogate is bad. getch0 then takes a character above 1FFFFFH as
   bad too. *)
PROCEDURE Utf8*(VAR d: Utf8State; b: INTEGER; VAR wc: INTEGER): INTEGER;
VAR lead, cnt, k, min, r: INTEGER;
BEGIN
  d.b[d.n] := b; INC(d.n);
  lead := d.b[0];
  IF lead < 80H THEN d.n := 0; wc := b; RETURN Utf8Byte END;
  IF (lead >= 0C2H) & (lead < 0E0H) THEN cnt := 2; wc := lead MOD 20H;
    min := 80H
  ELSIF (lead >= 0E0H) & (lead < 0F0H) THEN cnt := 3; wc := lead MOD 10H;
    min := 800H
  ELSIF (lead >= 0F0H) & (lead < 0F8H) THEN cnt := 4; wc := lead MOD 8;
    min := 10000H
  ELSIF (lead >= 0F8H) & (lead < 0FCH) THEN cnt := 5; wc := lead MOD 4;
    min := 200000H
  ELSIF (lead >= 0FCH) & (lead < 0FEH) THEN cnt := 6; wc := lead MOD 2;
    min := 4000000H
  ELSE cnt := 0
  END;
  r := Utf8Wide;
  IF cnt = 0 THEN r := Utf8Bad
  ELSE
    k := 1;
    WHILE (k < d.n) & (r = Utf8Wide) DO
      IF (d.b[k] < 80H) OR (d.b[k] >= 0C0H) THEN r := Utf8Bad
      ELSE wc := wc * 40H + d.b[k] MOD 40H
      END;
      INC(k)
    END;
    IF r = Utf8Wide THEN
      IF d.n < cnt THEN RETURN Utf8More END;
      IF (wc < min) OR (wc >= 0D800H) & (wc < 0E000H)
          OR (wc >= 200000H) THEN
        r := Utf8Bad
      END
    END
  END;
  IF r = Utf8Bad THEN wc := lead END;
  d.n := 0;
  RETURN r
END Utf8;

(* What getch0 does with a byte i below 20H or 7FH: ifilt's character,
   and ignored TRUE if it gives a message *)
PROCEDURE Filter*(i: INTEGER; VAR ignored: BOOLEAN): INTEGER;
BEGIN
  IF i = 7FH THEN ignored := TRUE; RETURN i END;
  ignored := ifilt[i] # i;
  RETURN ifilt[i]
END Filter;

(* Pushback *)

PROCEDURE Grow;
VAR n: Tchars; k: INTEGER;
BEGIN
  NEW(n, 2 * LEN(pbbuf^));
  FOR k := 0 TO pbp - 1 DO n[k] := pbbuf[k] END;
  pbbuf := n
END Grow;

(* Pushes back t, to be read next: pbbuf[pbp++] = t *)
PROCEDURE Unget*(t: Tchar);
BEGIN
  IF pbp >= LEN(pbbuf^) - 3 THEN Grow END;
  pbbuf[pbp] := t; INC(pbp)
END Unget;

(* pushback: t[0..n-1], to be read in that order *)
PROCEDURE Pushback*(t-: ARRAY OF Tchar; n: INTEGER);
BEGIN
  WHILE n > 0 DO DEC(n); Unget(t[n]) END
END Pushback;

(* cpushback: s, up to its 0X. The C's char is signed, as on x86, so a
   byte from 80H is pushed back as a negative tchar. *)
PROCEDURE CPushback*(s-: ARRAY OF CHAR);
VAR n, c: INTEGER;
BEGIN
  n := 0;
  WHILE (n < LEN(s)) & (s[n] # 0X) DO INC(n) END;
  WHILE n > 0 DO
    DEC(n); c := ORD(s[n]);
    IF c >= 80H THEN DEC(c, 100H) END;
    Unget(c)
  END
END CPushback;

(* Frames *)

(* macframe: the frame of the macro being read, or stk *)
PROCEDURE MacFrame*(): Frame;
VAR p: Frame;
BEGIN
  p := frame;
  WHILE (p # stk) & ((p.flags * {FlagString, FlagDiversion} # {})
      OR (p.loopf # {})) DO
    p := p.pframe
  END;
  RETURN p
END MacFrame;

(* macframe() != stk: a macro is being read *)
PROCEDURE InMacro*(): BOOLEAN;
BEGIN
  RETURN MacFrame() # stk
END InMacro;

(* TroffRegs's frame: the macro's local registers, made at need *)
PROCEDURE FrameRegs(): TroffRegs.Table;
VAR p: Frame;
BEGIN
  p := MacFrame();
  IF p = stk THEN RETURN NIL END;
  IF p.regs = NIL THEN p.regs := TroffRegs.NewTable() END;
  RETURN p.regs
END FrameRegs;

(* TroffMacros's local *)
PROCEDURE FrameMacros(create: BOOLEAN; VAR t: TroffMacros.Table): BOOLEAN;
VAR p: Frame;
BEGIN
  p := MacFrame();
  IF p = stk THEN t := NIL; RETURN FALSE END;
  IF create & (p.macros = NIL) THEN p.macros := TroffMacros.NewTable() END;
  t := p.macros;
  RETURN TRUE
END FrameMacros;

PROCEDURE NewFrame*(): Frame;
VAR p: Frame;
BEGIN
  NEW(p); p.nargs := 0; p.argv := NIL; p.pframe := NIL; TroffMacros.Stop(p.pip);
  p.ppendt := 0; p.pch := 0; p.lastpbp := 0; p.mname := 0;
  p.frameCnt := 0; p.tailCnt := 0; p.contp := NIL; p.regs := NIL;
  p.macros := NIL; p.loopf := {}; p.flags := {};
  RETURN p
END NewFrame;

(* pushi: reads m's text next, or standard input if m is NIL (.rd), in
   a new frame, nxf, called mname *)
PROCEDURE Push(m: TroffMacros.Macro; mname: INTEGER; flags: SET);
VAR p: Frame;
BEGIN
  p := nxf;
  p.pframe := frame; p.pip := ip; p.ppendt := TroffEnv.env.pendt;
  p.pch := ch; p.lastpbp := lastpbp; p.mname := mname; p.flags := flags;
  IF mname # Loop THEN
    p.frameCnt := frame.frameCnt + 1; p.tailCnt := frame.tailCnt + 1
  ELSE
    p.frameCnt := frame.frameCnt; p.tailCnt := frame.tailCnt;
    p.loopf := {LoopEval}
  END;
  lastpbp := pbp;
  TroffEnv.env.pendt := 0; ch := 0;
  frame := nxf; nxf := NewFrame();
  p.contp := m;
  IF m # NIL THEN TroffMacros.Open(ip, m) ELSE TroffMacros.OpenTty(ip) END
END Push;

(* pushi: reads m's text next, in a new frame, nxf, called mname *)
PROCEDURE Pushi*(m: TroffMacros.Macro; mname: INTEGER; flags: SET);
BEGIN
  Push(m, mname, flags)
END Pushi;

(* pushi(-2, 0, FLAG_PARAGRAPH), for parfmt: a frame that reads
   nothing, the paragraph's, that the main loops parfmt's traps run in
   return to (landing) *)
PROCEDURE PushParagraph*;
BEGIN
  Push(NIL, 0, {FlagParagraph}); TroffMacros.Stop(ip)
END PushParagraph;

(* pushi(-1, mname, 0), for .rd: reads standard input next, in a new
   frame, nxf, called mname, until rdtty ends it *)
PROCEDURE PushTty*(mname: INTEGER);
BEGIN
  ResetUtf8(ttyDec);
  Push(NIL, mname, {})
END PushTty;

(* popi: ends the frame being read, and gives the ch it saved. A loop
   whose condition was true (LoopNext) is read again from its start,
   in a frame that saves the same ch, and then 0 is given: the read
   ahead of the frame below waits under the loop. *)
PROCEDURE Popi*(): Tchar;
VAR p: Frame; c, d: Tchar;
BEGIN
  (* abandoned, the C would have longjmp'd: nothing is popped *)
  IF abandoned OR (frame = stk) THEN RETURN 0 END;
  p := frame;
  IF p.contp # NIL THEN TroffMacros.Close(ip) END;
  frame := p.pframe;
  ip := p.pip; TroffEnv.env.pendt := p.ppendt; lastpbp := p.lastpbp;
  c := p.pch;
  IF LoopNext IN p.loopf THEN
    d := ch; ch := c;
    Push(p.contp, p.mname, p.flags);
    c := 0; ch := d
  END;
  (* LOOP_FREE's ffree is the collector's. Down to a paragraph's
     frame, its trap's macro is done with: the C longjmps there, and
     the pch is lost *)
  IF FlagParagraph IN frame.flags THEN
    landing := frame; abandoned := TRUE; c := 0
  END;
  RETURN c
END Popi;

(* rdtty: the next character .rd reads from standard input, decoded as
   UTF-8 as a file's is (getch0): a bad sequence is told of, and the
   byte that showed it bad read on, less its top bit (#4b; the C's
   mbtowc on the bytes so far lost up to MB_CUR_MAX - 1 bytes after
   it). Two newlines in a row, or the input's end, end it: its frame
   is popped, the ch it saved dropped, and 0 given. The C's rbf then
   pops the frame below too, losing the rest of a macro .rd is in;
   here it is read on (#3b, as groff). A byte 0 ends it as rbf's popi
   does, giving the ch its frame saved. *)
PROCEDURE RdTty(): Tchar;
VAR buf: ARRAY 1 OF CHAR; n: LONGINT; err: UnixErrors.Error;
  b, r, wc: INTEGER; c: Tchar; ignored: BOOLEAN;
BEGIN
  LOOP
    IF ~UnixFiles.Read(0, buf, 0, 1, n, err) OR (n # 1) THEN EXIT END;
    b := ORD(buf[0]);
    IF b = Nl THEN INC(tty) ELSE tty := 1 END;
    IF tty = 3 THEN EXIT END;
    r := Utf8(ttyDec, b, wc);
    IF (r = Utf8Byte) & (b = 0) THEN RETURN Popi()
    ELSIF r = Utf8Byte THEN RETURN b
    ELSIF r = Utf8Wide THEN RETURN TroffChars.With(wc, TroffChars.CopyBit)
    ELSIF r = Utf8Bad THEN
      (* as getch0 does: the byte that showed it bad, less its top bit,
         filtered if not printable; a 0 or 7FH is dropped *)
      IllSeq(wc, TRUE, FALSE);
      c := b MOD 80H;
      IF (c >= 20H) & (c < 7FH) THEN RETURN c END;
      c := Filter(SHORT(c), ignored);
      IF ignored THEN IllSeq(b MOD 80H, FALSE, FALSE) END;
      IF (c # 0) & (c # 7FH) THEN RETURN c END
    END
  END;
  ResetUtf8(ttyDec);
  c := Popi(); tty := 0;
  IF quiet & (echo # NIL) THEN echo(TRUE) END;  (* echo_on *)
  RETURN 0
END RdTty;

(* Files *)

PROCEDURE CloseFile;
BEGIN
  IF ifile # NIL THEN RoffInput.Close(ifile); ifile := NIL END
END CloseFile;

(* popf: back to the file that did the .so *)
PROCEDURE PopF;
VAR err: UnixErrors.Error;
BEGIN
  IF cfpid[ifi] # NIL THEN
    (* The C loops on waitpid until it gives the pid, which would hang
       for ever if waitpid failed; Wait already tries again when a
       signal interrupts it, so a failure here is final, and is let
       go. The pipe was read to its end first, so the child isn't
       left blocked on writing to it. *)
    IF UnixProcesses.Wait(cfpid[ifi], err) THEN END;
    cfpid[ifi] := NIL
  END;
  DEC(ifi);
  SetCD(cfline[ifi]);
  ip := ipl[ifi]; TroffMacros.Stop(ipl[ifi]);
  ifile := ifl[ifi]; ifl[ifi] := NIL;
  (* what was left of the start lines, if they were being read *)
  IF ifile = NIL THEN ibufp := xbufp; eibuf := xeibuf
  ELSE ibufp := 0; eibuf := 0
  END
END PopF;

(* nextfile: the next file to read, in ifile, or TRUE if a .so's file
   ended and the one that did it goes on. At the end of the files given,
   the input is done, or standard input is read if no file was given
   (less -m's) or -i.

   atEnd is TRUE when a file has been read to its end. If that is the
   end of all the input, and its last line has no newline, one is given
   first (inputEnded): the C instead meets the end inside getword and
   ends the input there, losing the last word or request, and starting
   an empty page. groff ends the line, as poroff does (decision of
   2026-12-10, Phase 7.6). A .so's file still runs on into the next
   line, in both. *)
PROCEDURE NextFile(atEnd: BOOLEAN): BOOLEAN;
VAR p: String; r: RoffInput.Reader; err: UnixErrors.Error; take: BOOLEAN;
BEGIN
  LOOP
    CloseFile;
    take := FALSE;
    IF (nx # 0) OR (nmfi < mflg) THEN
      p := mfiles[nmfi]; INC(nmfi);
      take := p[0] # 0X
    END;
    IF ~take THEN
      IF ifi > 0 THEN PopF; RETURN TRUE END;
      DEC(nfiles);
      IF nfiles < 0 THEN
        DEC(nfo, mflg);
        IF (nfo # 0) & ~stdi THEN
          IF atEnd & (lastByte # Nl) THEN
            INC(nfo, mflg); INC(nfiles); inputEnded := TRUE;
            RETURN FALSE
          END;
          EndInput(0); RETURN FALSE
        END;
        INC(nfo);
        SetCD(0); ifile := NIL; stdi := FALSE; mflg := 0;
        cfname[ifi] := RoffStrings.New("<standard input>");
        RETURN FALSE
      END;
      p := files[argp]; INC(argp)
    END;
    SetCD(0);
    IF (p[0] = "-") & (p[1] = 0X) THEN
      ifile := NIL; cfname[ifi] := RoffStrings.New("<standard input>")
    ELSIF ~RoffInput.Open(p^, r, err) THEN
      TroffMsg.Begin; RoffDiag.String("cannot open file ");
      RoffDiag.String(p^); TroffMsg.End;
      DEC(nfo, mflg);
      EndInput(2); RETURN FALSE
    ELSE
      ifile := r; cfname[ifi] := RoffStrings.New(p^)
    END;
    INC(nfo);
    RETURN FALSE
  END
END NextFile;

(* The next byte of the file being read, in b, or FALSE at its end *)
PROCEDURE ReadByte(VAR b: INTEGER): BOOLEAN;
VAR c: CHAR; r: RoffInput.Reader;
BEGIN
  IF ifile # NIL THEN r := ifile
  ELSE
    IF stdin = NIL THEN stdin := RoffInput.OpenStdin("<standard input>") END;
    r := stdin
  END;
  IF RoffInput.Read(r, c) THEN b := ORD(c); RETURN TRUE END;
  RETURN FALSE
END ReadByte;

(* The next byte of the input's files, in b, or FALSE to read again:
   getch0's file part. The start lines come first, unless a -m is
   given (nx); then the files, opened by nextfile when nfo is 0 and at
   each one's end. A .so's file ended, the text that was being read is
   read on, or what was left of the file that did the .so. *)
PROCEDURE FileByte(VAR b: INTEGER): BOOLEAN;
BEGIN
  IF (donef # 0) OR ndone THEN EndInput(0); RETURN FALSE END;
  IF (nx = 0) & (ibufp < eibuf) THEN
    b := ORD(ibuf[ibufp]); INC(ibufp); RETURN TRUE
  END;
  ibufp := 0; eibuf := 0;
  IF nfo = 0 THEN
    IF NextFile(FALSE) THEN
      IF TroffMacros.Reading(ip) THEN RETURN FALSE END;
      IF ibufp < eibuf THEN b := ORD(ibuf[ibufp]); INC(ibufp); RETURN TRUE END
    END
  END;
  LOOP
    IF abandoned THEN RETURN FALSE END;
    nx := 0;
    IF inputEnded THEN inputEnded := FALSE
    ELSIF ReadByte(b) THEN lastByte := b; RETURN TRUE
    END;
    IF NextFile(TRUE) THEN
      IF TroffMacros.Reading(ip) THEN RETURN FALSE END;
      IF ibufp < eibuf THEN b := ORD(ibuf[ibufp]); INC(ibufp); RETURN TRUE END
    ELSIF inputEnded THEN lastByte := Nl; b := Nl; RETURN TRUE
    END
  END
END FileByte;

(* getch0: the next character, before getch looks at it *)
PROCEDURE Getch0*(): Tchar;
VAR i: Tchar; b, wc, k: INTEGER; g4, have, ignored: BOOLEAN;
BEGIN
  LOOP
    IF abandoned THEN RETURN Nl END;
    g4 := FALSE; have := TRUE;
    IF pbp > lastpbp THEN
      DEC(pbp); i := pbbuf[pbp]
    ELSIF TroffMacros.Reading(ip) THEN
      i := TroffMacros.Read(ip);
      IF i = 0 THEN
        (* CK's fix for a .bp followed by .. : the text's end waits *)
        IF (ejectWait # NIL) & (frame.pframe # NIL)
            & ejectWait(frame.pframe.tailCnt) THEN
          RETURN 0
        END;
        IF TroffMacros.IsTty(ip) THEN i := RdTty()
        ELSIF ~app THEN i := Popi()
        END
      END
    ELSE
      have := FileByte(b);
      IF have THEN
        k := Utf8(dec, b, wc);
        IF k = Utf8More THEN have := FALSE
        ELSIF k = Utf8Wide THEN
          i := TroffChars.With(wc, TroffChars.CopyBit); g4 := TRUE
        ELSE
          IF k = Utf8Bad THEN IllSeq(wc, TRUE, FALSE) END;
          i := b MOD 80H;
          IF (i >= 20H) & (i < 7FH) THEN g4 := TRUE
          ELSE
            i := Filter(SHORT(i), ignored);
            IF ignored THEN IllSeq(b MOD 80H, FALSE, FALSE) END;
            IF i = Nl THEN SetCD(GetCD() + 1) END
          END
        END
      END
    END;
    IF have & ~g4 & (raw = 0) THEN
      IF TroffChars.Cbits(i) = TroffChars.Imp THEN have := FALSE
      ELSIF ((i = 0) OR (i = 7FH)) & ~init THEN have := FALSE
      END
    END;
    IF have THEN
      IF (copyf = 0) & TroffChars.IsCopy(i) & (setuc0 # NIL) THEN
        i := setuc0(TroffChars.Cbits(i))
      END;
      IF (copyf = 0) & (i >= 0) & (i <= TroffChars.ByteMask) THEN
        i := TroffChars.Word(TroffChars.Bits(i)
          + TroffChars.Bits(TroffEnv.env.chbits))
      END;
      IF (TroffChars.Cbits(i) = TroffMacros.eschar) & (raw = 0) THEN
        IF (gflag # 0) & TroffChars.IsDi(i) THEN
          i := TroffChars.SetCbits(i, TroffChars.Presc)
        ELSE
          i := TroffChars.SetCbits(i, TroffChars.Esc)
        END
      END;
      RETURN i
    END
  END
END Getch0;

(* mainloop's half of its test for a page to end: TRUE if a text is
   being read and is at its end (ip && rbf0(ip) == 0), with tailCnt
   the frame below's tail_cnt *)
PROCEDURE AtTextEnd*(VAR tailCnt: INTEGER): BOOLEAN;
BEGIN
  IF TroffMacros.Reading(ip) & TroffMacros.AtEnd(ip)
      & (frame.pframe # NIL) THEN
    tailCnt := frame.pframe.tailCnt; RETURN TRUE
  END;
  RETURN FALSE
END AtTextEnd;

(* setrpt: \l's and \L's repeat, RPT, a count and the character *)
PROCEDURE SetRpt*;
VAR i, j: Tchar; n: INTEGER;
BEGIN
  INC(copyf); INC(raw);
  i := Getch0();
  DEC(copyf); DEC(raw);
  IF i < 0 THEN RETURN END;
  j := Getch0();
  IF TroffChars.Cbits(j) = TroffChars.Rpt THEN RETURN END;
  n := SHORT(i MOD 100H);
  WHILE n > 0 DO DEC(n); Unget(j) END
END SetRpt;

(* gchtab: k's marks, made room for *)
PROCEDURE GchGrow*(n: INTEGER);
VAR t: Sets; k, m: INTEGER;
BEGIN
  m := SHORT(LEN(gchtab^));
  IF n > m THEN
    NEW(t, n);
    FOR k := 0 TO m - 1 DO t[k] := gchtab[k] END;
    FOR k := m TO n - 1 DO t[k] := {} END;
    gchtab := t
  END
END GchGrow;

(* Marks k as the field, tab or leader character, or as beginning a
   ligature (bit), or not *)
PROCEDURE Mark*(k, bit: INTEGER; on: BOOLEAN);
BEGIN
  IF (k >= 0) & (k < LEN(gchtab^)) THEN
    IF on THEN INCL(gchtab[k], bit) ELSE EXCL(gchtab[k], bit) END
  END
END Mark;

(* getch's chartest: a character .char defines, where it may be one *)
PROCEDURE SetChar*(i: Tchar): Tchar;
VAR k: INTEGER;
BEGIN
  k := TroffChars.Cbits(i);
  IF (lgf = 0) & ~charf & (charDefined # NIL) & charDefined(k)
      & (noschr = 0) & ((argdelim = 0) OR (k # argdelim))
      & (~bol OR (k # TroffEnv.env.cc) & (k # TroffEnv.env.c2)) THEN
    i := setchar(i)
  END;
  RETURN i
END SetChar;

(* getch: the next character, its escapes, fields, \b, .char's
   characters done. A line's newline sets nlflg, and then each read
   gives a newline until nlflg is cleared. *)
PROCEDURE Getch*(): Tchar;
VAR i: Tchar; k: INTEGER;
BEGIN
  LOOP
    IF ch # 0 THEN
      i := ch;
      IF TroffChars.Cbits(i) = Nl THEN
        nlflg := TRUE; tailflg := TroffChars.IsTail(i)
      END;
      ch := 0;
      RETURN i
    END;
    IF nlflg THEN RETURN Nl END;
    i := Getch0();
    IF TroffChars.IsMot(i) THEN RETURN i END;
    k := TroffChars.Cbits(i);
    IF k = TroffChars.Esc THEN
      IF escape = NIL THEN RETURN Getch0() END;
      IF escape(i) THEN RETURN i END
    ELSIF (k >= LEN(gchtab^)) OR (gchtab[k] = {}) THEN
      RETURN i
    ELSIF k = Nl THEN
      nlflg := TRUE; tailflg := TroffChars.IsTail(i);
      RETURN k
    ELSIF k = TroffChars.Flss THEN
      INC(copyf); INC(raw);
      i := Getch0();
      IF TroffEnv.env.fi = 0 THEN flss := i END;
      DEC(copyf); DEC(raw)
    ELSIF k = TroffChars.Rpt THEN
      SetRpt
    ELSIF copyf # 0 THEN
      RETURN i
    ELSIF (LgBit IN gchtab[k]) & ~TroffChars.IsDi(i) & (lgf = 0)
        & (ligature # NIL) & ligature(i) THEN
      (* the C's goto chartest: a ligature is neither field nor \b *)
      RETURN SetChar(i)
    ELSIF (k = fc) OR (k = tabch) OR (k = ldrch) THEN
      IF setfield = NIL THEN RETURN i END;
      i := setfield(k);
      IF i # 0 THEN RETURN i END
    ELSIF k = 8 THEN
      IF backspace = NIL THEN RETURN i END;
      RETURN backspace()
    ELSE
      RETURN SetChar(i)
    END
  END
END Getch;

(* Lines *)

(* skip: past the spaces; TRUE if at the line's end, a message then
   if required *)
PROCEDURE Skip*(required: BOOLEAN): BOOLEAN;
VAR i: Tchar;
BEGIN
  REPEAT i := Getch() UNTIL TroffChars.Cbits(i) # ORD(" ");
  ch := i;
  IF nlflg & required THEN Missing END;
  RETURN nlflg
END Skip;

(* flushi: the rest of the line, in copy mode *)
PROCEDURE Flushi*;
VAR i: Tchar;
BEGIN
  IF nflush THEN RETURN END;
  ch := 0;
  INC(copyf);
  WHILE ~nlflg & ~((donef # 0) & (frame = stk)) & ~abandoned DO
    i := Getch()
  END;
  DEC(copyf)
END Flushi;

(* Names *)

(* What getach and the like read: .char's characters as theirs *)
PROCEDURE NameChar(): Tchar;
VAR i: Tchar;
BEGIN
  i := Getch();
  WHILE (TroffMacros.charOut # NIL)
      & TroffChars.IsXFunc(i, TroffChars.Char) DO
    i := TroffMacros.charOut(TroffChars.Sbits(i))
  END;
  RETURN i
END NameChar;

(* What ends a name, of i, its code j; a message for a byte from 80H,
   and with warn, for the others getach warns of *)
PROCEDURE Ends(i: Tchar; j: INTEGER; warn: BOOLEAN): BOOLEAN;
VAR ends: BOOLEAN;
BEGIN
  ends := TroffChars.IsMot(i)
    OR (j = TroffChars.XFunc) & (TroffChars.Fbits(i) # 0)
    OR (j = ORD(" ")) OR (j = Nl) OR ODD(j DIV 80H);
  IF ends THEN
    IF ~TroffChars.IsMot(i) & (j >= 80H) THEN IllSeq(j, FALSE, TRUE)
    ELSIF warn & TroffMsg.Warns(TroffMsg.WarnInput) THEN
      IF TroffChars.IsMot(i) & ~TroffChars.IsAdjMot(i) THEN
        TroffMsg.Error("motion terminates name")
      ELSIF (j = TroffChars.XFunc) & (TroffChars.Fbits(i) # 0) THEN
        TroffMsg.Error("illegal character terminates name")
      END
    END
  END;
  RETURN ends
END Ends;

(* getach: a character of a name, or 0 at its end, which is read next.
   As in the C, a code from 100H that has 80H clear is taken, its low
   seven bits given: 0 if they are. *)
PROCEDURE Getach*(): INTEGER;
VAR i: Tchar; j: INTEGER;
BEGIN
  INC(lgf);
  i := NameChar();
  j := TroffChars.Cbits(i);
  IF Ends(i, j, TRUE) THEN ch := i; j := 0 END;
  DEC(lgf);
  RETURN j MOD 80H
END Getach;

(* getxch: as getach, but the character itself, and kept *)
PROCEDURE Getxch*(): Tchar;
VAR i, k: Tchar; j: INTEGER; e: BOOLEAN;
BEGIN
  INC(lgf);
  i := Getch(); k := i;
  WHILE (TroffMacros.charOut # NIL)
      & TroffChars.IsXFunc(i, TroffChars.Char) DO
    i := TroffMacros.charOut(TroffChars.Sbits(i))
  END;
  j := TroffChars.Cbits(i);
  e := Ends(i, j, TRUE);
  DEC(lgf);
  RETURN k
END Getxch;

(* mgetach: as getach for a long name under -x 3, where nmctab's
   characters end it too *)
PROCEDURE Mgetach(): INTEGER;
VAR i: Tchar; j: INTEGER;
BEGIN
  INC(lgf);
  i := NameChar();
  j := TroffChars.Cbits(i);
  IF TroffChars.IsMot(i) OR (j = ORD(" ")) OR (j = Nl) OR (j >= 80H)
      OR (j < 32) & (j IN {16, 17, 18, 20, 21, 23}) THEN
    IF ~TroffChars.IsMot(i) & (j >= 80H) THEN IllSeq(j, FALSE, TRUE) END;
    ch := i; j := 0
  END;
  DEC(lgf);
  RETURN j MOD 80H
END Mgetach;

(* rgetach: getach, but under -x the characters nmctab marks end a
   request's name *)
PROCEDURE Rgetach*(): INTEGER;
VAR i: INTEGER;
BEGIN
  i := Getach();
  IF (xflag # 0) & (i < 32) & (i IN {16, 17, 18, 20, 21, 23}) THEN i := 0 END;
  RETURN i
END Rgetach;

PROCEDURE Getrq2*(): INTEGER;
VAR i, j: INTEGER;
BEGIN
  i := Rgetach();
  IF i # 0 THEN
    j := Rgetach();
    IF j # 0 THEN i := TroffChars.Pair(i, j) END
  END;
  RETURN i
END Getrq2;

(* The bytes of s from start, up to its 0X, pushed back as cpushback *)
PROCEDURE PushFrom(VAR s: ARRAY OF CHAR; start: INTEGER);
VAR n, c: INTEGER;
BEGIN
  n := start;
  WHILE s[n] # 0X DO INC(n) END;
  WHILE n > start DO
    DEC(n); c := ORD(s[n]);
    IF c >= 80H THEN DEC(c, 100H) END;
    Unget(c)
  END
END PushFrom;

(* maybemore: the rest of a long name, the two characters read in
   sofar. flags: 1, a new name may be made; 2, -2 for a long one not
   found. Under -x 2 the name is read raw from getch0 and what follows
   it pushed back; under -x 3 by mgetach. *)
PROCEDURE MaybeMore(sofar: INTEGER; flags: SET): INTEGER;
VAR buf: ARRAY NC + 2 OF CHAR; c: CHAR; i, n: INTEGER; nm: String;
  oraw: INTEGER; oinit, oapp, found: BOOLEAN; t: Tchar;

  PROCEDURE Retn(): INTEGER;
  BEGIN
    buf[i - 1] := c;
    IF xflag < 3 THEN PushFrom(buf, 2) END;
    raw := oraw; init := oinit; app := oapp;
    IF 1 IN flags THEN
      IF (i > 3) & (xflag >= 3) THEN sofar := -2 END
    ELSIF (i > 3) & (xflag >= 3) THEN
      buf[i - 1] := 0X;
      IF TroffMsg.Warns(TroffMsg.WarnMac) THEN
        TroffMsg.Begin; RoffDiag.String(buf);
        RoffDiag.String(": no such request"); TroffMsg.End
      END;
      sofar := 0
    ELSIF TroffMsg.Warns(TroffMsg.WarnSpace) & (i > 3)
        & (TroffMacros.Find(sofar, FALSE, FALSE) # NIL) THEN
      buf[i - 1] := 0X;
      nm := TroffNames.Name(sofar);
      TroffMsg.Begin; RoffDiag.String(nm^);
      RoffDiag.String(": missing space"); TroffMsg.End
    END;
    RETURN sofar
  END Retn;

BEGIN
  IF xflag < 2 THEN RETURN sofar END;
  oraw := raw; oinit := init; oapp := app;
  IF xflag = 2 THEN raw := 1 ELSE app := FALSE END;
  buf[0] := CHR(sofar MOD 100H); buf[1] := CHR(sofar DIV 100H MOD 100H);
  i := 2;
  REPEAT
    IF xflag < 3 THEN t := Getch0(); c := CHR(t MOD 100H)
    ELSE c := CHR(Mgetach())
    END;
    IF i + 1 >= NC + 1 THEN buf[i] := 0X; RETURN Retn() END;
    buf[i] := c; INC(i)
  UNTIL (c = 0X) OR (c = " ") OR (c = 9X) OR (c = 0AX);
  buf[i - 1] := 0X; buf[i] := 0X;
  IF i = 3 THEN RETURN Retn() END;
  n := TroffNames.Find(buf);
  found := n >= 0;
  IF ~found THEN
    IF ~(0 IN flags) THEN TroffNames.SetLast(buf); RETURN Retn() END;
    n := TroffNames.Add(buf) - TroffNames.MaxRq2
  END;
  IF xflag < 3 THEN Unget(ORD(c)) END;
  raw := oraw; init := oinit; app := oapp;
  RETURN TroffNames.MaxRq2 + n
END MaybeMore;

(* getrq: a request's or a macro's name; flags as MaybeMore's, and 4
   (Phase 7.3, chunk 2) *)
PROCEDURE Getrq*(flags: SET): INTEGER;
VAR i: INTEGER;
BEGIN
  i := Getrq2();
  IF i >= 256 THEN i := MaybeMore(i, flags) END;
  RETURN i
END Getrq;

(* getls: a name in brackets, ended by termc. With strp, a name ended
   by the line's end is not an error. *)
PROCEDURE Getls*(termc: INTEGER; VAR space: BOOLEAN; strp, create: BOOLEAN)
  : INTEGER;
VAR buf: ARRAY NC + 1 OF CHAR; c: INTEGER; i, j, n: INTEGER;
BEGIN
  j := -1; n := -1; i := 0;
  REPEAT
    IF xflag < 3 THEN c := Getach() ELSE c := Mgetach() END;
    IF i >= NC + 1 THEN RETURN -1 END;
    buf[i] := CHR(c); INC(i)
  UNTIL (c = 0) OR (c = termc);
  space := FALSE;
  IF c # termc THEN
    IF strp & ~nlflg THEN space := TRUE ELSE NoDelim(termc) END
  END;
  DEC(i); buf[i] := 0X;
  IF (i = 0) OR (c # termc) & (~strp OR nlflg) THEN j := 0
  ELSIF i <= 2 THEN j := TroffChars.Pair(ORD(buf[0]), ORD(buf[1]))
  ELSE
    n := TroffNames.Find(buf);
    IF n < 0 THEN
      IF create THEN n := TroffNames.Add(buf) - TroffNames.MaxRq2
      ELSE TroffNames.SetLast(buf)
      END
    END
  END;
  IF n >= 0 THEN RETURN TroffNames.MaxRq2 + n END;
  RETURN j
END Getls;

(* _getsn: a string's or a register's name: x, (xx, or [name] *)
PROCEDURE Getsn2*(VAR space: BOOLEAN; strp, create: BOOLEAN): INTEGER;
VAR i: INTEGER;
BEGIN
  space := FALSE;
  i := Getach();
  IF i = 0 THEN RETURN 0
  ELSIF i = ORD("(") THEN RETURN Getrq2()
  ELSIF (i = ORD("[")) & (xflag > 1) THEN
    RETURN Getls(ORD("]"), space, strp, create)
  END;
  RETURN i
END Getsn2;

PROCEDURE Getsn*(create: BOOLEAN): INTEGER;
VAR space: BOOLEAN;
BEGIN
  RETURN Getsn2(space, FALSE, create)
END Getsn;

(* getname: a file's name, in nextf; its first character, or 0X *)
PROCEDURE Getname*(): CHAR;
VAR i: Tchar; j, k, delim: INTEGER; n: String;
BEGIN
  INC(lgf);
  k := 0; delim := ORD(" ");
  LOOP
    i := Getch(); j := TroffChars.Cbits(i);
    IF (j < 32) OR (j = delim) OR (xflag = 0) & (j > 7EH) THEN EXIT END;
    IF (xflag # 0) & (k = 0) & (j = ORD('"')) THEN delim := j
    ELSE
      IF k + 1 >= LEN(nextf^) THEN
        NEW(n, 2 * LEN(nextf^)); COPY(nextf^, n^); nextf := n
      END;
      nextf[k] := CHR(j MOD 100H); INC(k); nextf[k] := 0X
    END
  END;
  nextf[k] := 0X;
  ch := i;
  DEC(lgf);
  RETURN nextf[0]
END Getname;

(* Requests *)

(* control's message, and AbortInput *)
PROCEDURE Exceeded(what-: ARRAY OF CHAR; n: INTEGER);
VAR s: String;
BEGIN
  TroffMsg.Begin;
  RoffDiag.String("Exceeded maximum "); RoffDiag.String(what);
  RoffDiag.String(" ("); RoffDiag.Int(n);
  RoffDiag.String(") when executing macro ");
  s := TroffNames.Name(frame.mname); RoffDiag.String(s^);
  RoffDiag.String(". Stack dump follows");
  TroffMsg.End;
  AbortInput(2)
END Exceeded;

(* control: carries out the request or macro a: a macro's text is
   pushed, its arguments read first if b. TRUE if it was. *)
PROCEDURE Control*(a: INTEGER; b: BOOLEAN): BOOLEAN;
VAR m: TroffMacros.Macro; p: Frame;
BEGIN
  IF a # 0 THEN m := TroffMacros.FindMx(a) ELSE m := NIL END;
  IF m = NIL THEN TroffMacros.NoSuch(a); RETURN FALSE END;
  (* Endless recursion, found as it happens: the C's limit was chosen
     as one no correct document would reach. A tail call's depth has
     no limit, unless .recursionlimit sets one. *)
  IF (maxRecursionDepth > 0) & (frame.frameCnt > maxRecursionDepth) THEN
    Exceeded("stack size", maxRecursionDepth); RETURN FALSE
  END;
  IF (maxTailDepth > 0) & (frame.tailCnt > maxTailDepth) THEN
    Exceeded("recursion depth", maxTailDepth); RETURN FALSE
  END;
  TroffNames.lastrq := a;
  IF m.f = NIL THEN
    nxf.nargs := 0;
    tailflg := FALSE;
    IF b & (collect # NIL) THEN collect END;
    Flushi;
    Pushi(m, a, m.flags);
    p := frame.pframe;
    IF tailflg & b & (p # stk) & (p.ppendt = 0) & (p.pch = 0)
        & TroffMacros.Same(p.pip, frame.pip)
        & (p.lastpbp = frame.lastpbp) THEN
      (* a macro called at the end of another: the other's frame is
         dropped, the call taking its place *)
      frame.pframe := p.pframe;
      DEC(frame.frameCnt);
      p^ := frame^;
      frame := p
    END;
    tailflg := FALSE;
    RETURN TRUE
  ELSIF b THEN
    m.f
  END;
  RETURN FALSE
END Control;

(* Files, the requests *)

(* sopso: reads the file r, process pid, until its end, then goes on
   where it was. The rest of the request's line is read first. *)
PROCEDURE SoPso*(r: RoffInput.Reader; pid: UnixProcesses.Process);
BEGIN
  cfname[ifi + 1] := RoffStrings.New(nextf^);
  (* The rest of the request's line first, so its newline is counted in
     this file, not the next: the C flushes after (PLAN.md, Phase 7.3,
     #1a) *)
  Flushi;
  cfline[ifi] := GetCD();
  SetCD(0);
  cfpid[ifi + 1] := pid;
  ifl[ifi] := ifile;
  ifile := r;
  ipl[ifi] := ip;
  TroffMacros.Stop(ip);
  INC(nx);
  nflush := TRUE;
  IF ifl[ifi] = NIL THEN xbufp := ibufp; xeibuf := eibuf END;
  INC(ifi)
END SoPso;

PROCEDURE CantOpen;
BEGIN
  TroffMsg.Begin; RoffDiag.String("can't open file ");
  RoffDiag.String(nextf^); TroffMsg.End
END CantOpen;

(* .so file *)
PROCEDURE CaseSo*;
VAR r: RoffInput.Reader; err: UnixErrors.Error;
BEGIN
  (* lgf is left raised, as in the C: the main loop clears it *)
  INC(lgf);
  nextf[0] := 0X;
  IF Skip(TRUE) THEN EndInput(2); RETURN END;
  r := NIL;
  IF (Getname() = 0X) OR ~RoffInput.Open(nextf^, r, err) OR (ifi >= NSO)
  THEN
    IF r # NIL THEN RoffInput.Close(r) END;
    CantOpen;
    IF gflag # 0 THEN RETURN END;
    EndInput(2); RETURN
  END;
  SoPso(r, NIL)
END CaseSo;

(* .nx [file]: the next file is file, or the next of those given; what
   is being read is dropped *)
PROCEDURE CaseNx*;
VAR b: BOOLEAN; c: CHAR;
BEGIN
  INC(lgf);
  b := Skip(FALSE);
  c := Getname();
  INC(nx);
  IF nmfi > 0 THEN DEC(nmfi) END;
  mfiles[nmfi] := RoffStrings.New(nextf^);
  b := NextFile(FALSE);
  IF abandoned THEN RETURN END;
  nlflg := TRUE; tailflg := FALSE;
  TroffMacros.Stop(ip); TroffEnv.env.pendt := 0;
  frame := stk; nxf := NewFrame()
END CaseNx;

(* .pso command: reads what the shell's command writes, as .so a
   file's; the command is the line's characters in UTF-8 *)
PROCEDURE CasePso*;
VAR i: Tchar; c, k: INTEGER; cmd: UnixProcesses.Command;
  p: UnixProcesses.Process; err: UnixErrors.Error; s: String;
BEGIN
  INC(lgf);
  nextf[0] := 0X;
  IF Skip(TRUE) THEN EndInput(2); RETURN END;
  IF ifi >= NSO THEN
    TroffMsg.Begin; RoffDiag.String("can't .pso"); TroffMsg.End;
    EndInput(2); RETURN
  END;
  k := 0;
  LOOP
    i := Getch(); c := TroffChars.Cbits(i);
    IF (c = Nl) OR (c = 0) OR abandoned THEN EXIT END;
    IF k + 7 >= LEN(nextf^) THEN
      NEW(s, 2 * LEN(nextf^)); COPY(nextf^, s^); nextf := s
    END;
    (* a character as UTF-8 (#5b, as groff), where the C took its low
       byte *)
    IF ~(TroffChars.IsCopy(i) & (c >= 80H)
        & TroffMacros.PutUtf8(c, nextf^, k)) THEN
      nextf[k] := CHR(c MOD 100H); INC(k)
    END
  END;
  nextf[k] := 0X;
  IF abandoned THEN RETURN END;
  cmd := UnixProcesses.NewCommand(Shell);
  UnixProcesses.Add(cmd, "-c"); UnixProcesses.Add(cmd, nextf^);
  UnixProcesses.SetOutput(cmd, UnixProcesses.pipe);
  IF ~UnixProcesses.Start(cmd, p, err) THEN
    (* the C's pipe or fork failing: its child's exec failing, it
       reads nothing *)
    TroffMsg.Begin; RoffDiag.String("can't fork"); TroffMsg.End;
    EndInput(2); RETURN
  END;
  SoPso(RoffInput.OpenFd(p.out, nextf^), p)
END CasePso;

(* .lf n [file]: the next line is line n, of file *)
PROCEDURE CaseLf*;
VAR n: INTEGER;
BEGIN
  IF Skip(FALSE) THEN RETURN END;
  IF hatoi # NIL THEN n := hatoi() ELSE n := 0 END;
  cfline[ifi] := n - 2; SetCD(n - 2);
  IF Skip(FALSE) THEN RETURN END;
  IF Getname() # 0X THEN cfname[ifi] := RoffStrings.New(nextf^) END
END CaseLf;

(* The start *)

(* Adds a line to the start lines: -r's, -d's *)
PROCEDURE Start*(line-: ARRAY OF CHAR);
VAR s: String; k, n: INTEGER;
BEGIN
  n := SHORT(RoffStrings.Length(line));
  IF eibuf + n + 1 > LEN(ibuf^) THEN
    NEW(s, 2 * (eibuf + n + 1));
    FOR k := 0 TO eibuf - 1 DO s[k] := ibuf[k] END;
    ibuf := s
  END;
  FOR k := 0 TO n - 1 DO ibuf[eibuf + k] := line[k] END;
  INC(eibuf, n); ibuf[eibuf] := 0X
END Start;

(* A file to read, of the arguments; "-" is standard input *)
PROCEDURE AddFile*(name-: ARRAY OF CHAR);
VAR t: Strings; k: INTEGER;
BEGIN
  IF nfiles = LEN(files^) THEN
    NEW(t, 2 * nfiles);
    FOR k := 0 TO nfiles - 1 DO t[k] := files[k] END;
    files := t
  END;
  files[nfiles] := RoffStrings.New(name); INC(nfiles)
END AddFile;

(* A -m's file, read before the files *)
PROCEDURE AddMacroFile*(name-: ARRAY OF CHAR);
VAR t: Strings; k, m: INTEGER;
BEGIN
  m := SHORT(LEN(mfiles^));
  IF mflg + 1 >= m THEN
    NEW(t, 2 * m);
    FOR k := 0 TO m - 1 DO t[k] := mfiles[k] END;
    FOR k := m TO 2 * m - 1 DO t[k] := NIL END;
    mfiles := t
  END;
  mfiles[mflg] := RoffStrings.New(name); INC(mflg)
END AddMacroFile;

(* init2's start of the input, the device's name dev given: the start
   lines are pushed back, and are also what the first file's read
   begins with when there is no -m *)
PROCEDURE Init*(dev-: ARRAY OF CHAR);
BEGIN
  init := FALSE;
  nfo := 0; ifile := NIL; copyf := 0; raw := 0;
  Start(".ds .T "); Start(dev); Start(0AX);
  SetCD(-1);  (* the start line's newline makes it 0 *)
  PushFrom(ibuf^, 0);
  ibufp := 0;
  nx := mflg
END Init;

(* .F (n4.c): the name of the file being read, empty if none *)
PROCEDURE GetF(VAR v: TroffRegs.Value);
BEGIN
  v.kind := TroffRegs.Text;
  IF cfname[ifi] # NIL THEN TroffRegs.PutString(v.text, cfname[ifi]^) END
END GetF;

PROCEDURE InitGchtab;
VAR k: INTEGER;
BEGIN
  NEW(gchtab, NChars);
  FOR k := 0 TO NChars - 1 DO gchtab[k] := {} END;
  gchtab[TroffChars.Leader] := {LdrBit};
  gchtab[TroffChars.Imp] := {FcBit};
  gchtab[8] := {Special}; gchtab[9] := {TabBit}; gchtab[Nl] := {Special};
  gchtab[TroffChars.Rpt] := {Special}; gchtab[TroffChars.Flss] := {Special};
  gchtab[ORD("f")] := {Special}
END InitGchtab;

PROCEDURE InitFilter;
VAR k: INTEGER;
BEGIN
  FOR k := 0 TO 31 DO ifilt[k] := 0 END;
  FOR k := 1 TO 10 DO ifilt[k] := k END;
  ifilt[4] := 0
END InitFilter;

VAR k: INTEGER;
BEGIN
  ch := 0; nlflg := FALSE; tailflg := FALSE; copyf := 0; raw := 0;
  init := TRUE; app := FALSE; lgf := 0; charf := FALSE; noschr := 0;
  bol := FALSE; escAtBol := FALSE; argdelim := 0; nflush := FALSE; donef := 0;
  lastByte := Nl; inputEnded := FALSE;
  ndone := FALSE; abandoned := FALSE; exiting := FALSE; landing := NIL; error := 0;
  em := 0; maxRecursionDepth := MaxRecursionDepth; maxTailDepth := 0; xflag := 1; gflag := 0;
  fc := TroffChars.Imp; tabch := 9; ldrch := TroffChars.Leader; flss := 0;
  stdi := FALSE; tty := 0; ResetUtf8(ttyDec);
  NEW(pbbuf, NC); pbp := 0; lastpbp := 0;
  TroffMacros.Stop(ip);
  stk := NewFrame(); frame := stk; nxf := NewFrame();
  ResetUtf8(dec);
  NEW(ibuf, 256); ibuf[0] := 0X; ibufp := 0; eibuf := 0;
  xbufp := 0; xeibuf := 0;
  nx := 0; nfo := 0;
  NEW(mfiles, 4); mflg := 0; nmfi := 0;
  FOR k := 0 TO 3 DO mfiles[k] := NIL END;
  NEW(files, 4); nfiles := 0; argp := 0;
  ifile := NIL; stdin := NIL; ifi := 0;
  FOR k := 0 TO NSO DO
    cfname[k] := NIL; cfline[k] := 0; ifl[k] := NIL;
    TroffMacros.Stop(ipl[k]); cfpid[k] := NIL
  END;
  InitGchtab; InitFilter;
  NEW(nextf, 64); nextf[0] := 0X;
  doneBegin := NIL; doneWords := NIL; doneBreak := NIL; eject := NIL;
  nextPage := NIL; trailer := NIL; stop := NIL; echo := NIL; quiet := FALSE; escape := NIL; setfield := NIL; backspace := NIL;
  charDefined := NIL; setchar := NIL; setuc0 := NIL; ejectWait := NIL;
  hatoi := NIL; realpage := NIL; collect := NIL;
  TroffMsg.where := Where; TroffMsg.stack := StackDump;
  TroffRegs.frame := FrameRegs; TroffMacros.local := FrameMacros;
  TroffRegs.Enter(".F", GetF)
END TroffInput.
