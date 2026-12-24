MODULE col;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* col: filters reverse and half-line motions out of nroff's output, so
   that a terminal or printer that moves only forward can show it.

   Ported from heirloom-doctools' col/col.c (main, outc, store, fetch,
   emit, incr, decr, wsinsert, incr_line, wcscrwidth), at 2e9b0c6, under
   its licence, the CDDL (LICENSE.d/OPENSOLARIS.LICENSE). Its headers:

	CDDL HEADER START

	The contents of this file are subject to the terms of the
	Common Development and Distribution License (the "License").
	You may not use this file except in compliance with the License.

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

	Copyright 2007 Sun Microsystems, Inc.  All rights reserved.
	Use is subject to license terms.

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

   How it works: the page is a ring of PL half-lines, each a string of
   characters. The input moves a current half-line (ll) up and down;
   line, the current one, is worked on in lbuff and stored back into the
   ring when ll moves. A half-line is written out when the input moves
   PL half-lines below it, or at the end. Half-lines are numbered in
   steps of 2 for a full line, and odd ones are written as a forward
   half-line feed (ESC 9) from the even one above.

   What the C does, which this keeps:
   - Input is read with getwchar under C.UTF-8: glibc's decoder takes
     sequences of up to 6 bytes (values to 7FFFFFFFH) and refuses
     overlong ones and surrogates. A byte it refuses ends the input,
     silently, as the end of the file does.
   - A last line with no newline is lost: a half-line is stored only
     when the input moves off it.
   - SO and SI shift into and out of the "greek" set, an EUC idea: after
     SO, a printable ASCII character c is given to mbtowc as the one byte
     c + 80H, and if that makes a character, the character is put in
     its place. Under UTF-8 one byte alone never does, but mbtowc keeps
     an incomplete sequence from call to call, so "SO _7" (DFH B7H) puts
     U+07F7, as Mbtowc below works out. The other effect SO was to have,
     in emit, was disabled upstream ("greeked++; FIXME").
   - Options are parsed as glibc's getopt parses them, permuting: an
     unknown one gets getopt's message, named by argv[0], then the
     usage; any operand gets the usage; "--" ends the options.
   - "col: Line too long" exits 2 when a character is put at a column
     past LINELN, and "col: Line too long." (with a period) exits 1 when
     the buffer would run over.
   - Where the C runs past lbuff, which is undefined, this stops
     instead (a difference, PLAN.md, Phase 3.2). Its last place can be
     filled, after which wcslen and the loop in fetch read on past it,
     and wsinsert, which opens up to 5 places without a check, can push
     the end of the line past it, writing over what the compiler put
     after the array: the reference then sometimes ends with "Line too
     long.", sometimes aborts in free(), sometimes goes on. Here lbuff
     has Slack places more, so that what is read past LbuffEnd is 0 or
     what wsinsert put there, and a wsinsert that would fill the last of
     them ends col with "col: Line too long." and 1.

   What poroff does that the C doesn't (docs/user/differences.md):
   - A control sequence, ESC [, its parameter and intermediate bytes
     (20H..3FH) and its final byte (40H..7EH), as nroff -Tansi writes
     for bold and italic, is read as one (the C reads ESC [ alone, so
     the rest came out as text). Without -p it is dropped; with -p it
     is passed on taking no columns, stored in the half-line as ESC and
     one negative number, Seq's index in seqs. One that is broken off
     by any other byte is dropped, and the byte read as usual. *)

IMPORT RoffInput, RoffOut, RoffDiag, RoffArgs, RoffCtype,
  S := RoffStrings;

CONST
  PL = 256;  (* half-lines in the ring *)
  LineLn = 4096;
  Slack = 16;
  LbuffEnd = LineLn - 1;  (* the last place in lbuff that is used *)
  Esc = 1BX; Rlf = 0BX; Si = 0FX; So = 0EX; Bs = 08X;
  Eof = -1;
  SeqMax = 64;  (* the longest control sequence passed on *)

TYPE
  Line = POINTER TO ARRAY OF INTEGER;
  Seq = POINTER TO ARRAY OF CHAR;  (* a control sequence, with its 0X *)
  Seqs = POINTER TO ARRAY OF Seq;

VAR
  page: ARRAY PL OF Line;
  lbuff: ARRAY LineLn + Slack OF INTEGER;
  line: LONGINT;  (* the C's line: an index into lbuff *)
  wsBlank: ARRAY 2 OF INTEGER;
  escChars, underline, tempOff, smart: BOOLEAN;
  bflag, xflag, fflag, pflag: BOOLEAN;
  half: INTEGER;
  cp, lp: INTEGER;  (* the input's column; the column line is at *)
  ll, llh, mustwr: INTEGER;
  pcp: INTEGER;  (* the output's column *)
  cline: INTEGER;  (* emit's: the half-line the output is on *)
  stdin: RoffInput.Reader;
  inputEnded: BOOLEAN;
  greek: BOOLEAN;  (* after SO *)
  (* mbtowc's hidden state: the sequence begun, by its first byte, the
     bytes it has and the bytes it still needs, and its value so far *)
  mbLead, mbHave, mbNeed, mbVal: INTEGER;
  held: INTEGER;  (* a character read and given back, or Eof *)
  hasHeld: BOOLEAN;
  seqs: Seqs;  (* -p's control sequences, each kept once *)
  nseqs: INTEGER;

(* A message and a newline, then the exit *)
PROCEDURE Die(msg-: ARRAY OF CHAR; code: INTEGER);
BEGIN
  RoffDiag.Start; RoffDiag.String(msg); RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Exit(code)
END Die;

(* The next character of standard input, as getwchar under C.UTF-8; Eof
   at the end and from a byte the decoder refuses on *)
PROCEDURE GetWchar(): INTEGER;
  VAR ch: CHAR; b, n, c, min: INTEGER;
BEGIN
  IF hasHeld THEN hasHeld := FALSE; RETURN held END;
  IF inputEnded OR ~RoffInput.Read(stdin, ch) THEN
    inputEnded := TRUE; RETURN Eof
  END;
  b := ORD(ch);
  IF b < 80H THEN RETURN b
  ELSIF b < 0C2H THEN inputEnded := TRUE; RETURN Eof
  ELSIF b < 0E0H THEN n := 1; c := b - 0C0H; min := 80H
  ELSIF b < 0F0H THEN n := 2; c := b - 0E0H; min := 800H
  ELSIF b < 0F8H THEN n := 3; c := b - 0F0H; min := 10000H
  ELSIF b < 0FCH THEN n := 4; c := b - 0F8H; min := 200000H
  ELSIF b < 0FEH THEN n := 5; c := b - 0FCH; min := 4000000H
  ELSE inputEnded := TRUE; RETURN Eof
  END;
  WHILE n > 0 DO
    IF ~RoffInput.Read(stdin, ch) OR (ORD(ch) DIV 40H # 2) THEN
      inputEnded := TRUE; RETURN Eof
    END;
    c := c * 40H + ORD(ch) MOD 40H; DEC(n)
  END;
  IF (c < min) OR (c >= 0D800H) & (c <= 0DFFFH) THEN
    inputEnded := TRUE; RETURN Eof
  END;
  RETURN c
END GetWchar;

(* mbtowc(&wc, &b, 1) under glibc's C.UTF-8, with its state kept from
   call to call: TRUE, and wc, when b completes a character. Worked out
   from glibc 2.43 by the bytes col can give it, A1H..FEH (PLAN.md,
   Phase 3.2): a byte that can't begin a sequence, or can't come next
   in the one begun, is refused, and a sequence begun is kept through
   the refusals, waiting for one that can. The second byte after E0H,
   F0H, F8H, FCH and EDH is held to the ranges that keep a sequence
   from being overlong or a surrogate; after EDH, none of A1H..FEH can
   follow, so every later byte is refused. *)
PROCEDURE Mbtowc(b: INTEGER; VAR wc: INTEGER): BOOLEAN;
  VAR lo, hi: INTEGER;
BEGIN
  IF mbNeed = 0 THEN
    mbLead := b; mbHave := 1;
    IF (b >= 0C2H) & (b <= 0DFH) THEN mbNeed := 1; mbVal := b - 0C0H
    ELSIF (b >= 0E0H) & (b <= 0EFH) THEN mbNeed := 2; mbVal := b - 0E0H
    ELSIF (b >= 0F0H) & (b <= 0F7H) THEN mbNeed := 3; mbVal := b - 0F0H
    ELSIF (b >= 0F8H) & (b <= 0FBH) THEN mbNeed := 4; mbVal := b - 0F8H
    ELSIF (b >= 0FCH) & (b <= 0FDH) THEN mbNeed := 5; mbVal := b - 0FCH
    END;
    RETURN FALSE
  END;
  lo := 80H; hi := 0BFH;
  IF mbHave = 1 THEN
    CASE mbLead OF
    | 0E0H: lo := 0A0H
    | 0F0H: lo := 90H
    | 0F8H: lo := 88H
    | 0FCH: lo := 84H
    | 0EDH: hi := 9FH
    ELSE
    END
  END;
  IF (b < lo) OR (b > hi) THEN RETURN FALSE END;
  mbVal := mbVal * 40H + b MOD 40H; INC(mbHave); DEC(mbNeed);
  IF mbNeed > 0 THEN RETURN FALSE END;
  wc := mbVal;
  RETURN TRUE
END Mbtowc;

(* putwchar(c) under C.UTF-8. A negative c, the WEOF that -p can store
   after an ESC at the end, fails there and writes nothing. *)
PROCEDURE PutWchar(c: INTEGER);
  VAR n, i, lead: INTEGER; b: ARRAY 6 OF CHAR;
BEGIN
  IF c < 0 THEN RETURN END;
  IF c < 80H THEN RoffOut.Char(CHR(c)); RETURN END;
  IF c < 800H THEN n := 2; lead := 0C0H
  ELSIF c < 10000H THEN n := 3; lead := 0E0H
  ELSIF c < 200000H THEN n := 4; lead := 0F0H
  ELSIF c < 4000000H THEN n := 5; lead := 0F8H
  ELSE n := 6; lead := 0FCH
  END;
  FOR i := n - 1 TO 1 BY -1 DO
    b[i] := CHR(80H + c MOD 40H); c := c DIV 40H
  END;
  b[0] := CHR(lead + c);
  RoffOut.Bytes(b, n)
END PutWchar;

PROCEDURE PutChar(ch: CHAR);
BEGIN
  RoffOut.Char(ch)
END PutChar;

(* wcscrwidth: the columns c takes, 0 for one with none, 1 for 0X *)
PROCEDURE Width(c: INTEGER): INTEGER;
  VAR w: INTEGER;
BEGIN
  IF c = 0 THEN RETURN 1 END;
  IF c < 0 THEN RETURN 0 END;  (* a control sequence's mark *)
  w := RoffCtype.Width(c);
  IF w > 0 THEN RETURN w END;
  RETURN 0
END Width;

(* incr_line: moves line on amt places, if the buffer has them *)
PROCEDURE IncrLine(amt: INTEGER);
BEGIN
  IF line < LbuffEnd - amt + 1 THEN INC(line, amt)
  ELSE Die("col: Line too long.", 1)
  END
END IncrLine;

PROCEDURE WcsLen(s-: ARRAY OF INTEGER; i: LONGINT): LONGINT;
  VAR j: LONGINT;
BEGIN
  j := i;
  WHILE s[j] # 0 DO INC(j) END;
  RETURN j - i
END WcsLen;

(* wcslcpy(dst + d, src + s, size): at most size - 1 characters and a 0
   after them, none at all if size is 0. The one call where the two
   overlap moves characters to the left, so copying forward is right. *)
PROCEDURE WcsLcpy(VAR dst: ARRAY OF INTEGER; d: LONGINT;
    src-: ARRAY OF INTEGER; s, size: LONGINT);
  VAR n, i: LONGINT;
BEGIN
  IF size > 0 THEN
    n := WcsLen(src, s);
    IF n > size - 1 THEN n := size - 1 END;
    FOR i := 0 TO n - 1 DO dst[d + i] := src[s + i] END;
    dst[d + n] := 0
  END
END WcsLcpy;

(* wsinsert(lbuff + s, n): opens n places at s, moving the rest of the
   string and its 0 right *)
PROCEDURE WsInsert(s: LONGINT; n: INTEGER);
  VAR p: LONGINT;
BEGIN
  p := s + WcsLen(lbuff, s);
  IF p + n >= LEN(lbuff) - 1 THEN Die("col: Line too long.", 1) END;
  WHILE p >= s DO lbuff[p + n] := lbuff[p]; DEC(p) END
END WsInsert;

(* Puts c at column cp of the current half-line, over what is there *)
PROCEDURE Outc(c: INTEGER);
  VAR n, i, width, widthl, widthc, c1, c2, c3, c4, c5, c6, c7: INTEGER;
    p1: LONGINT;
BEGIN
  IF lp > cp THEN line := 0; lp := 0 END;
  (* on to column cp, filling 0s with blanks; an escape sequence takes
     no columns and a backspace one back. (The C's local esc_chars is
     set here and never read.) *)
  WHILE lp < cp DO
    CASE lbuff[line] OF
    | ORD(Esc): IncrLine(1)
    | 0: lbuff[line] := ORD(" "); INC(lp)
    | ORD(Bs): DEC(lp)
    ELSE INC(lp, Width(lbuff[line]))
    END;
    IncrLine(1)
  END;
  (* past characters already overstruck, "__^H^HXX" for a wide one *)
  WHILE lbuff[line] = ORD(Bs) DO
    n := 0;
    WHILE lbuff[line] = ORD(Bs) DO INC(n); DEC(lp); IncrLine(1) END;
    WHILE (n > 0) & (lp < cp) DO
      i := Width(lbuff[line]); IncrLine(1);
      DEC(n, i); INC(lp, i)
    END
  END;
  (* past the C's smart sequences, ESC [ ^H ESC ] c, and poroff's
     control sequences, ESC and a mark *)
  WHILE lbuff[line] = ORD(Esc) DO
    IF lbuff[line + 1] < Eof THEN IncrLine(2) ELSE IncrLine(6) END
  END;
  widthc := Width(c);
  widthl := Width(lbuff[line]);
  IF bflag OR (lbuff[line] = 0) OR (lbuff[line] = ORD(" ")) THEN
    (* c replaces what is there *)
    IF (lbuff[line] = 0) OR (widthl = widthc) THEN
      lbuff[line] := c
    ELSIF widthl > widthc THEN
      n := widthl - widthc;
      WsInsert(line, n);
      lbuff[line] := c; IncrLine(1);
      FOR i := 0 TO n - 1 DO lbuff[line] := ORD(" "); IncrLine(1) END;
      line := 0; lp := 0
    ELSIF line < LbuffEnd THEN
      (* c is wider: it takes the places of the characters after too *)
      n := widthc - widthl;
      p1 := line + 1;
      WHILE (n > 0) & (p1 < LbuffEnd) DO
        i := lbuff[p1]; INC(p1); DEC(n, Width(i))
      END;
      lbuff[line] := c;
      IF p1 < LbuffEnd THEN
        WcsLcpy(lbuff, line + 1, lbuff, p1, LbuffEnd - line - 1)
      ELSE
        Die("col: Line too long.", 1)
      END
    ELSE
      Die("col: Line too long.", 1)
    END
  ELSE
    (* overstruck: c after what is there and a backspace, the rest of
       the line moved right *)
    IF smart & (widthl = 1) & (widthc = 1) THEN
      (* in the "smart" mode -p passes ESC ] on, as ESC [ ^H ESC ] c *)
      IncrLine(1);
      c1 := lbuff[line]; lbuff[line] := ORD(Esc); IncrLine(1);
      c2 := lbuff[line]; lbuff[line] := ORD("["); IncrLine(1);
      c3 := lbuff[line]; lbuff[line] := ORD(Bs); IncrLine(1);
      c4 := lbuff[line]; lbuff[line] := ORD(Esc); IncrLine(1);
      c5 := lbuff[line]; lbuff[line] := ORD("]"); IncrLine(1);
      c6 := lbuff[line]; lbuff[line] := c; IncrLine(1);
      WHILE c1 # 0 DO
        c7 := lbuff[line]; lbuff[line] := c1; IncrLine(1);
        c1 := c2; c2 := c3; c3 := c4; c4 := c5; c5 := c6; c6 := c7
      END
    ELSIF (widthl = 1) & (widthc = 1) THEN
      IncrLine(1);
      c1 := lbuff[line]; lbuff[line] := ORD(Bs); IncrLine(1);
      c2 := lbuff[line]; lbuff[line] := c; IncrLine(1);
      WHILE c1 # 0 DO
        c3 := lbuff[line]; lbuff[line] := c1; IncrLine(1);
        c1 := c2; c2 := c3
      END
    ELSE
      IF widthc > widthl THEN width := widthc ELSE width := widthl END;
      i := 0;
      WHILE i < width DO
        c1 := lbuff[line]; IncrLine(1); INC(i, Width(c1))
      END;
      WsInsert(line, width + (width - widthc + 1));
      FOR i := 0 TO width - 1 DO lbuff[line] := ORD(Bs); IncrLine(1) END;
      lbuff[line] := c; IncrLine(1);
      FOR i := widthc TO width - 1 DO
        lbuff[line] := ORD(" "); IncrLine(1)
      END
    END;
    lp := 0; line := 0
  END
END Outc;

(* -p: puts a control sequence's ESC and mark in at column cp of the
   current half-line, before what is there, moving the rest right. The
   C's ESC pairs go through Outc, as an overstrike, which over text
   already there (after a reverse feed) loses the ESC and cuts the line
   off after the pair; a sequence is put in whole instead. *)
PROCEDURE InsertSeq(mark: INTEGER);
BEGIN
  IF lp > cp THEN line := 0; lp := 0 END;
  WHILE lp < cp DO  (* as in Outc *)
    CASE lbuff[line] OF
    | ORD(Esc): IncrLine(1)
    | 0: lbuff[line] := ORD(" "); INC(lp)
    | ORD(Bs): DEC(lp)
    ELSE INC(lp, Width(lbuff[line]))
    END;
    IncrLine(1)
  END;
  WsInsert(line, 2);
  lbuff[line] := ORD(Esc); IncrLine(1); lbuff[line] := mark; IncrLine(1)
END InsertSeq;

(* Puts c in the current half-line where line is, and moves on *)
PROCEDURE Put(c: INTEGER);
BEGIN
  IncrLine(1); lbuff[line] := c
END Put;

(* Stores lbuff as half-line lno *)
PROCEDURE Store(lno: INTEGER);
  VAR size: LONGINT;
BEGIN
  lno := lno MOD PL;
  size := WcsLen(lbuff, 0) + 2;
  NEW(page[lno], size);
  WcsLcpy(page[lno]^, 0, lbuff, 0, size)
END Store;

(* Makes half-line lno the current one *)
PROCEDURE Fetch(lno: INTEGER);
  VAR p: LONGINT;
BEGIN
  lno := lno MOD PL;
  p := 0;
  WHILE lbuff[p] # 0 DO lbuff[p] := 0; INC(p) END;
  line := 0; lp := 0;
  IF page[lno] # NIL THEN WcsLcpy(lbuff, 0, page[lno]^, 0, LineLn) END
END Fetch;

(* Writes s out as half-line lineno, with the feeds to get there and
   blanks put back as tabs (unless -x) *)
PROCEDURE Emit(s-: ARRAY OF INTEGER; lineno: INTEGER);
  VAR ncp, c: INTEGER; p: LONGINT;
BEGIN
  IF s[0] # 0 THEN
    WHILE cline < lineno - 1 DO PutChar(0AX); pcp := 0; INC(cline, 2) END;
    IF cline # lineno THEN PutChar(Esc); PutChar("9"); INC(cline) END;
    IF pcp # 0 THEN PutChar(0DX) END;
    pcp := 0;
    p := 0;
    LOOP
      IF s[p] = 0 THEN EXIT END;
      ncp := pcp;
      WHILE s[p] = ORD(" ") DO
        INC(p); INC(ncp);
        IF (ncp MOD 8 = 0) & ~xflag THEN pcp := ncp; PutChar(09X) END
      END;
      IF s[p] = 0 THEN EXIT END;
      WHILE pcp < ncp DO PutChar(" "); INC(pcp) END;
      c := s[p];
      (* a control sequence's mark writes the whole sequence, and the ESC
         before it nothing *)
      IF c < Eof THEN RoffOut.String(seqs[Eof - 1 - c]^)
      ELSIF (c # ORD(Esc)) OR (s[p + 1] >= Eof) THEN PutWchar(c)
      END;
      IF c = ORD(Bs) THEN
        IF (p >= 2) & (s[p - 2] = ORD(Esc)) THEN INC(pcp) ELSE DEC(pcp) END
      ELSE
        INC(pcp, Width(c))
      END;
      INC(p)
    END
  END
END Emit;

(* After ESC [: reads the rest of a control sequence. With -p, TRUE and
   its mark, the index of its text in seqs, Eof - 1 - mark; without, or
   for one broken off or too long, FALSE. *)
PROCEDURE ReadSeq(VAR mark: INTEGER): BOOLEAN;
  VAR buf: ARRAY SeqMax + 1 OF CHAR; n, c, i: INTEGER; s: Seq; t: Seqs;
BEGIN
  buf[0] := Esc; buf[1] := "["; n := 2;
  LOOP
    c := GetWchar();
    IF (c < 20H) OR (c > 7EH) THEN  (* broken off: c read as usual *)
      hasHeld := TRUE; held := c; RETURN FALSE
    END;
    IF n < SeqMax THEN buf[n] := CHR(c) END;
    INC(n);
    IF c >= 40H THEN EXIT END
  END;
  IF ~pflag OR (n > SeqMax) THEN RETURN FALSE END;
  buf[n] := 0X;
  i := 0;
  WHILE (i < nseqs) & (seqs[i]^ # buf) DO INC(i) END;
  IF i = nseqs THEN
    IF nseqs = LEN(seqs^) THEN
      NEW(t, 2 * nseqs);
      FOR i := 0 TO nseqs - 1 DO t[i] := seqs[i] END;
      seqs := t
    END;
    NEW(s, n + 1); COPY(buf, s^);
    seqs[nseqs] := s; i := nseqs; INC(nseqs)
  END;
  mark := Eof - 1 - i;
  RETURN TRUE
END ReadSeq;

(* Down a half-line *)
PROCEDURE Incr;
BEGIN
  Store(ll); INC(ll);
  IF ll > llh THEN llh := ll END;
  IF (ll >= mustwr) & (page[ll MOD PL] # NIL) THEN
    Emit(page[ll MOD PL]^, ll - PL);
    INC(mustwr);
    page[ll MOD PL] := NIL
  END;
  Fetch(ll)
END Incr;

(* Up a half-line, unless that one is already written *)
PROCEDURE Decr;
BEGIN
  IF ll > mustwr - PL THEN Store(ll); DEC(ll); Fetch(ll) END
END Decr;

(* Parses the options as glibc's getopt with "bfxp" *)
(* The usage, then the exit *)
PROCEDURE Usage;
BEGIN
  RoffDiag.Start; RoffDiag.String("usage:"); RoffDiag.Char(09X);
  RoffDiag.String("col [-bfxp]"); RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Exit(2)
END Usage;

PROCEDURE Options;
  VAR i, operands: INTEGER; j: LONGINT; arg, name: S.String;
    done: BOOLEAN;
BEGIN
  operands := 0; done := FALSE;
  FOR i := 1 TO RoffArgs.count - 1 DO
    arg := RoffArgs.Get(i);
    IF done OR (arg[0] # "-") OR (arg[1] = 0X) THEN
      INC(operands)
    ELSIF (arg[1] = "-") & (arg[2] = 0X) THEN
      done := TRUE
    ELSE
      j := 1;
      WHILE arg[j] # 0X DO
        CASE arg[j] OF
        | "b": bflag := TRUE
        | "x": xflag := TRUE
        | "f": fflag := TRUE
        | "p": pflag := TRUE
        ELSE
          name := RoffArgs.Get(0);
          RoffDiag.Start; RoffDiag.String(name^);
          RoffDiag.String(": invalid option -- '"); RoffDiag.Char(arg[j]);
          RoffDiag.String("'"); RoffDiag.Ln; RoffDiag.End;
          Usage
        END;
        INC(j)
      END
    END
  END;
  IF operands > 0 THEN Usage END
END Options;

VAR c, i, wc, mark: INTEGER;

BEGIN
  stdin := RoffInput.OpenStdin("-"); inputEnded := FALSE;
  greek := FALSE; mbNeed := 0; hasHeld := FALSE;
  NEW(seqs, 8); nseqs := 0;
  bflag := FALSE; xflag := FALSE; fflag := FALSE; pflag := FALSE;
  Options;
  FOR i := 0 TO PL - 1 DO page[i] := NIL END;
  FOR i := 0 TO LEN(lbuff) - 1 DO lbuff[i] := 0 END;
  wsBlank[0] := ORD(" "); wsBlank[1] := 0;
  smart := FALSE; tempOff := FALSE; underline := FALSE; escChars := FALSE;
  half := 0; cp := 0; lp := 0; ll := 0; llh := 0; pcp := 0; cline := 0;
  mustwr := PL;
  line := 0;
  LOOP
    c := GetWchar();
    IF c = Eof THEN EXIT END;
    IF underline & tempOff & (c > ORD(" ")) THEN
      (* -p: underlining (ESC X ... ESC Y) is turned back on after a
         newline turned it off *)
      Outc(ORD(Esc));
      IF lbuff[line] # 0 THEN IncrLine(1) END;
      lbuff[line] := ORD("X"); IncrLine(1);
      lbuff[line] := 0; tempOff := FALSE
    END;
    IF c # ORD(Bs) THEN escChars := FALSE END;
    CASE c OF
    | 0AH:
      IF underline & ~tempOff THEN
        IF lbuff[line] # 0 THEN IncrLine(1) END;
        lbuff[line] := ORD(Esc); Put(ORD("Y")); IncrLine(1);
        lbuff[line] := 0;
        tempOff := TRUE
      END;
      Incr; Incr;
      cp := 0
    | 0:
    | ORD(Esc):
      c := GetWchar();
      CASE c OF
      | ORD("7"):  (* reverse full line feed *)
        Decr; Decr
      | ORD("8"):  (* reverse half line feed *)
        IF fflag THEN
          Decr
        ELSE
          DEC(half);
          IF half < -1 THEN Decr; Decr; INC(half, 2) END
        END
      | ORD("9"):  (* forward half line feed *)
        IF fflag THEN
          Incr
        ELSE
          INC(half);
          IF half > 0 THEN Incr; Incr; DEC(half, 2) END
        END
      | ORD("["):  (* a control sequence: poroff's *)
        IF ReadSeq(mark) THEN  (* passed on *)
          InsertSeq(mark);
          smart := FALSE  (* as the C's ESC [ did *)
        END
      ELSE
        IF pflag THEN  (* passed through *)
          Outc(ORD(Esc));
          Put(c); IncrLine(1);
          lbuff[line] := 0;
          escChars := TRUE;
          IF c = ORD("X") THEN underline := TRUE END;
          IF (c = ORD("Y")) & underline THEN
            underline := FALSE; tempOff := FALSE
          END;
          IF c = ORD("]") THEN smart := TRUE END;
        END
      END
    | ORD(So):
      greek := TRUE
    | ORD(Si):
      greek := FALSE
    | ORD(Rlf):
      Decr; Decr
    | 0DH:
      cp := 0
    | 09H:
      INC(cp, 8); DEC(cp, cp MOD 8)
    | ORD(Bs):
      IF escChars THEN
        lbuff[line] := ORD(Bs); IncrLine(1); lbuff[line] := 0
      ELSIF cp > 0 THEN
        DEC(cp)
      END
    | ORD(" "):
      INC(cp)
    ELSE
      IF RoffCtype.IsPrint(c) THEN
        (* a printable ASCII c here is neither a control nor a space, as
           the C asks of it *)
        IF greek & (c < 80H) & Mbtowc(c + 80H, wc) THEN c := wc END;
        Outc(c);
        INC(cp, Width(c));
        IF cp + 1 > LineLn THEN Die("col: Line too long", 2) END
      END
    END
  END;
  FOR i := 0 TO PL - 1 DO
    IF page[(mustwr + i) MOD PL] # NIL THEN
      Emit(page[(mustwr + i) MOD PL]^, mustwr + i - PL)
    END
  END;
  Emit(wsBlank, (llh + 1) - (llh + 1) MOD 2);
  RoffDiag.Exit(0)
END col.
