MODULE PmSlug;
(*
 * Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.
 *
 * Derived from Plan 9 source code published at the 9fans list by Rob Pike,
 * <http://lists.cse.psu.edu/archives/9fans/2002-February/015773.html>
 *
 * Copyright (C) 2003, Lucent Technologies Inc. and others.
 * All Rights Reserved.
 *
 * Distributed under the terms of the Lucent Public License Version 1.02.
 *)
(*	from "slug.cc	1.7 (gritter) 7/29/06", "slug.h	1.5 (gritter)
	10/31/05", "misc.cc	1.3 (gritter) 10/30/05" and "misc.h	1.3
	(gritter) 10/30/05" *)
(*
 * Translated from C++ to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* PmSlug: pm's input, troff's ditroff cut into slugs, and its messages.

   Ported from heirloom-doctools' mpm/slug.cc (the slug's methods,
   getutf, getstr, quadrant, arc_extreme, getDy, eofslug, getslug),
   slug.h and misc.cc (FATAL, WARNING, the globals), at 2e9b0c6, under
   their licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE).

   A slug is a piece of the ditroff: a line of text up to its "n"
   (VBOX), or one of the "x X" commands the mpm macros write (SP, BS,
   US, BF, UF, PT, BT, END, TM, COORD, NE, MC, CMD, PARM), or a page's
   "p" (PAGE). Its text is kept, rewritten (absolute motions made
   relative to its start), in one buffer that grows across every input
   file, and a slug's text runs from its dp to the next slug's.

   The C reads with stdio; this reads each file whole into memory
   (SetInput) and takes it a byte at a time, as getc would, its fscanf
   and sscanf numbers through RoffStrings.Strtol.

   What differs from the C (PLAN.md, Phase 16.2, chunk 2):
   - The C's "grew input buffer to %d characters" warning, which told
     of its buffer growing, is gone (the user's #4b).
   - Memory bugs, fixed (decision 11): an "x" line of 4096 bytes or
     more read whole, not in pieces read again as ditroff; a "D" line
     read only to its end, where sscanf and getstr went on past it into
     what wasn't yet read; a "D~" with an x and no y; the end of the
     file inside a "C", "N", "D" or "#" line, or after "x" or the
     digits of a motion, where the C looped for ever adding bytes of
     255; after "c" or the two digits, one UTF-8 character, a byte that
     begins none taken alone, where mblen read on past its buffer to
     the end of the file; an "x X" line with no word, taken as an empty
     word, not the last one read; a TM slug's "x X TM " looked for in
     its own text, where strindex read on to a NUL past the buffer;
     and "unknown input character" with fewer than 50 bytes before it,
     where the C showed bytes before its buffer.
   - Numbers a C scanf doesn't set, left as whatever was in the
     variable, are 0, but for the font, the size and MC's columns and
     offset, which keep the last value given, as in the C. *)

IMPORT S := RoffStrings, RoffOut, RoffDiag, RoffReals;

CONST
  (* slug types: slug.h's slugtypes, and stdio's EOF *)
  Eof* = -1;
  None* = 0;  (* can't happen *)
  Vbox* = 1;  (* Vertical Box: printable stuff *)
  Sp* = 2;  (* paddable SPace *)
  Bs* = 3;  (* start Breakable Stream *)
  Us* = 4;  (* start Unbreakable Stream *)
  Bf* = 5;  (* start Breakable Float *)
  Uf* = 6;  (* start Unbreakable Float *)
  Pt* = 7;  (* start Page Top material (header) *)
  Bt* = 8;  (* start page BoTtom material (footer) *)
  End* = 9;  (* ENDs of groups *)
  Neutral* = 10;  (* NEUTRALized slugs can do no harm *)
  Page* = 11;  (* beginning of PAGE in troff input *)
  Tm* = 12;  (* Terminal Message to appear during output *)
  Coord* = 13;  (* output page COORDinates *)
  Ne* = 14;  (* NEed command *)
  Mc* = 15;  (* Multiple-Column command *)
  Cmd* = 16;  (* misc CoMmanDs: FC, FL, BP *)
  Parm* = 17;  (* misc PARaMeters: NP, FO *)

  (* cmdtypes *)
  FC* = 0;  (* Freeze 2-Column material *)
  FL* = 1;  (* FLush all floats before reading more stream *)
  BP* = 2;  (* Break Page *)

  (* parmtypes *)
  NP* = 0;  (* distance of top margin from page top (New Page) *)
  FO* = 1;  (* distance of bottom margin from page top (FOoter) *)
  PL* = 2;  (* distance of physical page bottom from page top *)
  MF* = 3;  (* minimum fullness required for padding *)
  CT* = 4;  (* tolerance for division into two columns *)
  WARN* = 5;  (* warnings to stderr? *)
  DBG* = 6;  (* debugging flag *)

  MsgSize = 4096;  (* FATAL's and WARNING's buf *)
  HeadLen = 4096;  (* headstr's *)

TYPE
  Slug* = POINTER TO SlugDesc;
  SlugDesc* = RECORD
    serialnum-: INTEGER;
    dp-: INTEGER;  (* offset of its text in the buffer *)
    linenum-: INTEGER;  (* input line number (approx) for this slug *)
    font-: INTEGER;  (* font in effect at slug beginning *)
    size-: REAL;  (* size in effect at slug beginning *)
    seen*: INTEGER;  (* 0 until output *)
    ncol-: INTEGER;  (* number of columns (1 or 2) *)
    offset-: INTEGER;  (* horizontal offset for 2 columns *)
    type*: INTEGER;  (* Vbox, Sp, ... *)
    parm*: INTEGER;  (* parameter *)
    base*: INTEGER;  (* "depth" of this slug (from n command) *)
    hpos*: INTEGER;  (* abs horizontal position *)
    dv*: INTEGER;  (* height of this slug above its input Vpos *)
    (* the C's union of ht, the "height" of a VBOX (from n), and parm2,
       a second parameter of the others *)
    parm2*: INTEGER;
    (* the slug after it in its file's array, the C's this+1, which
       ends its text *)
    next*: Slug
  END;

VAR
  progname: S.String;
  linenum*: INTEGER;  (* input line number, across every file *)
  wantwarn*: BOOLEAN;  (* warnings to standard error too *)
  (* dbg = 1: dump slugs; 2: dump ranges; 4: report function entry;
     8: follow queue progress; 16: follow page fill progress; 32: the
     columns; Dbg tests a bit *)
  dbg*: INTEGER;
  pn*, userpn*: INTEGER;  (* actual and user-defined page numbers *)
  pagetop*, pagebot*: INTEGER;  (* printing margins *)
  physbot*: INTEGER;  (* physical bottom of the page *)

  (* the message being built for Warning or Fatal *)
  msg: ARRAY MsgSize OF CHAR;
  mlen: INTEGER;

  (* raw text input collects here: inbuf, and its length, wherebuf *)
  inbuf: S.String;
  inlen: INTEGER;

  (* the file being read, whole, and where getc is in it *)
  input: S.String;
  inputLen, inputPos: LONGINT;

  (* getslug's statics, kept from one file to the next *)
  serialnum: INTEGER;
  baseV: INTEGER;  (* first V command of preceding slug *)
  curV, curH: INTEGER;
  curFont: INTEGER;
  curSize: REAL;
  baseadj: INTEGER;
  curNcol, curOffset: INTEGER;  (* multi-column stuff *)
  numout: INTEGER;  (* slugout's: VBOXes put out *)

  (* arc_extreme's results, for getDy *)
  xmin, ymin, xmax, ymax: LONGREAL;

PROCEDURE ["C", "sqrt"] CSqrt(x: LONGREAL): LONGREAL;

PROCEDURE SetName*(s-: ARRAY OF CHAR);
BEGIN
  progname := S.New(s); RoffDiag.SetName(s)
END SetName;

(* ---- messages: misc.cc ---- *)

(* Begins a message *)
PROCEDURE Msg*(s-: ARRAY OF CHAR);
BEGIN
  mlen := 0;
  WHILE (mlen < LEN(s)) & (s[mlen] # 0X) & (mlen < MsgSize - 1) DO
    msg[mlen] := s[mlen]; INC(mlen)
  END
END Msg;

(* The message's next byte; vsnprintf's buf keeps 4095 *)
PROCEDURE MsgChar*(ch: CHAR);
BEGIN
  IF mlen < MsgSize - 1 THEN msg[mlen] := ch; INC(mlen) END
END MsgChar;

PROCEDURE MsgStr*(s-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO MsgChar(s[i]); INC(i) END
END MsgStr;

(* n as "%d" *)
PROCEDURE MsgInt*(n: LONGINT);
  VAR d: ARRAY 24 OF CHAR; i: INTEGER;
BEGIN
  IF n < 0 THEN MsgChar("-"); n := -n END;
  i := 0;
  REPEAT d[i] := CHR(ORD("0") + n MOD 10); INC(i); n := n DIV 10 UNTIL n = 0;
  WHILE i > 0 DO DEC(i); MsgChar(d[i]) END
END MsgInt;

(* The message as the C's fputs writes buf: to its first NUL (a "%c"
   of a NUL byte ends it there) *)
PROCEDURE Emit(toErr: BOOLEAN);
  VAR i: INTEGER;
BEGIN
  RoffOut.Ln; RoffOut.String("#MESSAGE TO USER:  ");
  i := 0;
  WHILE (i < mlen) & (msg[i] # 0X) DO RoffOut.Char(msg[i]); INC(i) END;
  IF toErr THEN
    RoffDiag.Start; RoffDiag.String(progname^); RoffDiag.String(": ");
    i := 0;
    WHILE (i < mlen) & (msg[i] # 0X) DO RoffDiag.Char(msg[i]); INC(i) END;
    RoffDiag.End
  END
END Emit;

(* WARNING: the message on standard output, and on standard error if
   -w or "x X PARM WARN" asked for warnings *)
PROCEDURE Warning*;
BEGIN
  Emit(wantwarn)
END Warning;

(* FATAL: the message on both, and an exit with status 1 *)
PROCEDURE Fatal*;
BEGIN
  Emit(TRUE); RoffDiag.Exit(1)
END Fatal;

(* Whether dbg has bit, the C's dbg & bit *)
PROCEDURE Dbg*(bit: INTEGER): BOOLEAN;
BEGIN
  RETURN ODD(dbg DIV bit)
END Dbg;

(* printf's "%d" of n on standard output *)
PROCEDURE Int*(n: LONGINT);
BEGIN
  RoffOut.Int(n)
END Int;

(* printf's "%g" of x on standard output *)
PROCEDURE G*(x: LONGREAL);
  VAR s: ARRAY 64 OF CHAR;
BEGIN
  RoffReals.G(x, s); RoffOut.String(s)
END G;

(* C's (int) of x: truncated toward zero; a NaN, or a value beyond an
   int, gives MIN(INTEGER), as x86's conversion does (the C's is
   undefined) *)
PROCEDURE Trunc*(x: LONGREAL): INTEGER;
BEGIN
  IF ~((x > -2147483649.0D0) & (x < 2147483648.0D0)) THEN RETURN MIN(INTEGER)
  ELSIF x >= 0 THEN RETURN SHORT(ENTIER(x))
  ELSE RETURN -SHORT(ENTIER(-x))
  END
END Trunc;

(* C's a / b of ints: truncated toward zero *)
PROCEDURE Quot*(a, b: INTEGER): INTEGER;
BEGIN
  IF (a >= 0) = (b > 0) THEN RETURN a DIV b ELSE RETURN -((-a) DIV b) END
END Quot;

PROCEDURE Max*(a, b: INTEGER): INTEGER;
BEGIN
  IF a > b THEN RETURN a ELSE RETURN b END
END Max;

PROCEDURE Min*(a, b: INTEGER): INTEGER;
BEGIN
  IF a < b THEN RETURN a ELSE RETURN b END
END Min;

(* ---- the slug's methods ---- *)

(* coalesce: with the next slug, which so takes in its text *)
PROCEDURE Coalesce*(s: Slug);
BEGIN
  (* pretty grimy, but meant to ensure that all output goes out *)
  s.next.dp := s.dp
END Coalesce;

(* typname: printable slug type, in t *)
PROCEDURE TypName*(s: Slug; VAR t: ARRAY OF CHAR);
  VAR d: ARRAY 24 OF CHAR; i, j: INTEGER; n: LONGINT;
BEGIN
  CASE s.type OF
  | Eof: COPY("EOF", t)
  | Vbox: COPY("VBOX", t)
  | Sp: COPY("SP", t)
  | Bs: COPY("BS", t)
  | Us: COPY("US", t)
  | Bf: COPY("BF", t)
  | Uf: COPY("UF", t)
  | Pt: COPY("PT", t)
  | Bt: COPY("BT", t)
  | End: COPY("END", t)
  | Neutral: COPY("NEUT", t)
  | Page: COPY("PAGE", t)
  | Tm: COPY("TM", t)
  | Coord: COPY("COORD", t)
  | Ne: COPY("NE", t)
  | Cmd: COPY("CMD", t)
  | Parm: COPY("PARM", t)
  ELSE  (* MC among them, as in the C *)
    COPY("weird type ", t); j := 11;
    n := s.type;
    IF n < 0 THEN t[j] := "-"; INC(j); n := -n END;
    i := 0;
    REPEAT d[i] := CHR(ORD("0") + n MOD 10); INC(i); n := n DIV 10 UNTIL n = 0;
    WHILE i > 0 DO DEC(i); t[j] := d[i]; INC(j) END;
    t[j] := 0X
  END
END TypName;

(* The message's next part, s's type name *)
PROCEDURE MsgType*(s: Slug);
  VAR t: ARRAY 50 OF CHAR;
BEGIN
  TypName(s, t); MsgStr(t)
END MsgType;

(* headstr: the start of its text, blanks and newlines dropped, given
   to p *)
PROCEDURE HeadStr(s: Slug; p: PROCEDURE (ch: CHAR));
  VAR n, i: INTEGER; ch: CHAR;
BEGIN
  n := s.next.dp - s.dp;
  IF n >= HeadLen THEN n := HeadLen END;
  FOR i := 0 TO n - 1 DO
    ch := inbuf[s.dp + i];
    IF (ch # 0AX) & (ch # 09X) & (ch # 0X) & (ch # " ") THEN p(ch) END
  END
END HeadStr;

(* The message's next part, s's headstr *)
PROCEDURE MsgHead*(s: Slug);
BEGIN
  HeadStr(s, MsgChar)
END MsgHead;

PROCEDURE OutHead*(s: Slug);
BEGIN
  HeadStr(s, RoffOut.Char)
END OutHead;

(* neutralize: render s a no-op *)
PROCEDURE Neutralize*(s: Slug);
BEGIN
  CASE s.type OF
  | Page, Uf, Bf, Parm:
    s.type := Neutral; Coalesce(s)
  ELSE
    Msg("neutralized "); MsgInt(s.type); MsgStr(" ("); MsgType(s);
    MsgStr(") with "); MsgHead(s); MsgChar(0AX); Warning
  END
END Neutralize;

(* dump: print the contents of a slug, for debugging *)
PROCEDURE Dump*(s: Slug);
  VAR t: ARRAY 50 OF CHAR; i: INTEGER;
BEGIN
  RoffOut.String("# "); Int(s.serialnum); RoffOut.Char(" ");
  TypName(s, t);  (* "%-4.4s" *)
  i := 0;
  WHILE (i < 4) & (t[i] # 0X) DO RoffOut.Char(t[i]); INC(i) END;
  WHILE i < 4 DO RoffOut.Char(" "); INC(i) END;
  RoffOut.String(" parm "); Int(s.parm);
  RoffOut.String(" dv "); Int(s.dv);
  RoffOut.String(" base "); Int(s.base);
  RoffOut.String(" s"); G(s.size);
  RoffOut.String(" f"); Int(s.font);
  RoffOut.String(" H"); Int(s.hpos); RoffOut.Ln;
  RoffOut.String("#"); RoffOut.Char(09X); RoffOut.Char(09X); OutHead(s); RoffOut.Ln
END Dump;

(* slugout: add the slug to the output, in column col *)
PROCEDURE SlugOut*(s: Slug; col: INTEGER);
  CONST Mark = "x X TM ";
  VAR p, k, endp: INTEGER;
BEGIN
  INC(s.seen);
  IF s.seen > 1 THEN
    Msg(""); MsgType(s); MsgStr(" slug #"); MsgInt(s.serialnum);
    MsgStr(" seen "); MsgInt(s.seen); MsgStr(" times ["); MsgHead(s);
    MsgStr("]"); MsgChar(0AX); Warning
  END;
  endp := s.next.dp;
  IF s.type = Tm THEN
    (* strindex: "x X TM " in its text, the message after it *)
    p := s.dp; k := 0;
    WHILE (p < endp) & (k < LEN(Mark) - 1) DO
      k := 0;
      WHILE (k < LEN(Mark) - 1) & (p + k < endp) & (inbuf[p + k] = Mark[k]) DO
        INC(k)
      END;
      IF k < LEN(Mark) - 1 THEN INC(p) END
    END;
    IF k < LEN(Mark) - 1 THEN
      Msg("strange TM ["); MsgHead(s); MsgStr("]"); MsgChar(0AX); Fatal
    END;
    INC(p, LEN(Mark) - 1);
    RoffDiag.Start; RoffDiag.Int(userpn); RoffDiag.Char(09X);  (* page # as prefix *)
    WHILE p < endp DO RoffDiag.Char(inbuf[p]); INC(p) END;
    RoffDiag.End
  ELSIF s.type = Coord THEN
    p := s.dp;
    WHILE (p < endp) & (inbuf[p] # 0AX) DO RoffOut.Char(inbuf[p]); INC(p) END;
    RoffOut.String(" # P "); Int(userpn);
    RoffOut.String(" X "); Int(s.hpos + col * s.offset);
    RETURN
  ELSIF s.type = Vbox THEN
    IF numout > 0 THEN  (* BUG??? might miss something *)
      IF s.size = Trunc(s.size) THEN
        RoffOut.Char("s"); Int(Trunc(s.size)); RoffOut.Ln
      ELSE
        RoffOut.String("s-23 "); G(s.size); RoffOut.Ln
      END;
      RoffOut.Char("f"); Int(s.font); RoffOut.Ln
    END;
    INC(numout);
    RoffOut.Char("H"); Int(s.hpos + col * s.offset); RoffOut.Ln
  END;
  p := s.dp;
  WHILE p < endp DO RoffOut.Char(inbuf[p]); INC(p) END
END SlugOut;

(* ---- troff output-specific functions ---- *)

(* The next file to read, whole *)
PROCEDURE SetInput*(buf: S.String; len: LONGINT);
BEGIN
  input := buf; inputLen := len; inputPos := 0
END SetInput;

(* getc: the next byte, or Eof *)
PROCEDURE Getc*(): INTEGER;
BEGIN
  IF inputPos < inputLen THEN INC(inputPos); RETURN ORD(input[inputPos - 1])
  ELSE inputPos := inputLen + 1; RETURN Eof
  END
END Getc;

(* ungetc of the byte Getc gave; nothing for Eof *)
PROCEDURE Ungetc*(c: INTEGER);
BEGIN
  IF c # Eof THEN DEC(inputPos) ELSIF inputPos > inputLen THEN inputPos := inputLen END
END Ungetc;

PROCEDURE IsDigit(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c >= ORD("0")) & (c <= ORD("9"))
END IsDigit;

(* fscanf's "%d": blanks skipped, then a number, n set and TRUE if
   there is one, else the blanks and a sign read and FALSE *)
PROCEDURE ScanInt(VAR n: INTEGER): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  IF inputPos > inputLen THEN inputPos := inputLen END;
  WHILE (inputPos < inputLen) & S.IsSpace(input[inputPos]) DO INC(inputPos) END;
  i := inputPos;
  n := S.Strtol(input^, i);
  IF i > inputPos THEN inputPos := i; RETURN TRUE END;
  IF (inputPos < inputLen) & ((input[inputPos] = "-") OR (input[inputPos] = "+")) THEN
    INC(inputPos)
  END;
  RETURN FALSE
END ScanInt;

(* fscanf's "%f": blanks skipped, then a number, x set if there is one *)
PROCEDURE ScanReal(VAR x: REAL);
  VAR i: LONGINT; v: LONGREAL;
BEGIN
  IF inputPos > inputLen THEN inputPos := inputLen END;
  WHILE (inputPos < inputLen) & S.IsSpace(input[inputPos]) DO INC(inputPos) END;
  i := inputPos;
  v := RoffReals.Strtod(input^, i);
  IF i > inputPos THEN inputPos := i; x := RoffReals.Single(SHORT(v)) END
END ScanReal;

PROCEDURE Addc(c: INTEGER);
  VAR b: S.String; i: INTEGER;
BEGIN
  IF inlen = LEN(inbuf^) THEN
    NEW(b, 2 * LEN(inbuf^));
    FOR i := 0 TO inlen - 1 DO b[i] := inbuf[i] END;
    inbuf := b
  END;
  inbuf[inlen] := CHR(c MOD 256); INC(inlen)
END Addc;

(* adds: s to its first NUL *)
PROCEDURE Adds(s-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO Addc(ORD(s[i])); INC(i) END
END Adds;

PROCEDURE AddInt(n: INTEGER);
  VAR s: ARRAY 24 OF CHAR; m: LONGINT; i, j: INTEGER; c: CHAR;
BEGIN
  m := n; IF m < 0 THEN m := -m END;
  i := 0;
  REPEAT s[i] := CHR(ORD("0") + m MOD 10); INC(i); m := m DIV 10 UNTIL m = 0;
  IF n < 0 THEN s[i] := "-"; INC(i) END;
  FOR j := 0 TO i DIV 2 - 1 DO c := s[j]; s[j] := s[i - 1 - j]; s[i - 1 - j] := c END;
  s[i] := 0X; Adds(s)
END AddInt;

(* getutf: one UTF-8 character added, its bytes as many as its first
   says, while they continue it; a byte that begins none, alone; a NUL
   adds nothing, as the C's adds stops at it *)
PROCEDURE AddUtf;
  VAR c, n: INTEGER;
BEGIN
  c := Getc();
  IF c = Eof THEN RETURN END;
  IF c # 0 THEN Addc(c) END;
  IF (c >= 0C2H) & (c <= 0DFH) THEN n := 1
  ELSIF (c >= 0E0H) & (c <= 0EFH) THEN n := 2
  ELSIF (c >= 0F0H) & (c <= 0F4H) THEN n := 3
  ELSE n := 0
  END;
  WHILE n > 0 DO
    c := Getc();
    IF (c >= 80H) & (c <= 0BFH) THEN Addc(c); DEC(n)
    ELSE Ungetc(c); n := 0
    END
  END
END AddUtf;

(* The rest of the line (fgets), newline and all, added *)
PROCEDURE AddLine(VAR line: S.String);
  VAR start: LONGINT; c: INTEGER;
BEGIN
  start := inlen;
  REPEAT c := Getc(); IF c # Eof THEN Addc(c) END
  UNTIL (c = Eof) OR (c = 0AH);
  line := S.Sub(inbuf^, start, inlen - start)
END AddLine;

(* getstr: the next word at line[p] (blanks, tabs and newlines skip),
   p left after it; FALSE at the end *)
PROCEDURE GetStr(line-: ARRAY OF CHAR; VAR p: LONGINT; VAR w: S.String): BOOLEAN;
  VAR start: LONGINT;
BEGIN
  WHILE (line[p] = " ") OR (line[p] = 09X) OR (line[p] = 0AX) DO INC(p) END;
  IF line[p] = 0X THEN RETURN FALSE END;
  start := p;
  WHILE (line[p] # " ") & (line[p] # 09X) & (line[p] # 0AX) & (line[p] # 0X) DO
    INC(p)
  END;
  w := S.Sub(line, start, p - start);
  RETURN TRUE
END GetStr;

(* sscanf's "%d" at line[p], p left after it; n unchanged if none *)
PROCEDURE SInt(line-: ARRAY OF CHAR; VAR p: LONGINT; VAR n: INTEGER): BOOLEAN;
  VAR i: LONGINT; v: INTEGER;
BEGIN
  i := p; v := S.Strtol(line, i);
  IF i > p THEN p := i; n := v; RETURN TRUE END;
  RETURN FALSE
END SInt;

(* sscanf's "%s" at line[p], p left after it; w unchanged if none *)
PROCEDURE SWord(line-: ARRAY OF CHAR; VAR p: LONGINT; VAR w: S.String): BOOLEAN;
  VAR start: LONGINT;
BEGIN
  WHILE S.IsSpace(line[p]) DO INC(p) END;
  IF line[p] = 0X THEN RETURN FALSE END;
  start := p;
  WHILE (line[p] # 0X) & ~S.IsSpace(line[p]) DO INC(p) END;
  w := S.Sub(line, start, p - start);
  RETURN TRUE
END SWord;

(* ---- the bounding box of a circular arc, Eric Grosse, 24 May 84 ----

   Conceptually, this routine generates a list consisting of the
   start, end, and whichever north, east, south, and west points lie on
   the arc. The bounding box is then the range of this list.
       list = {start,end}
       j = quadrant(start)
       k = quadrant(end)
       if( j==k && long way 'round )  append north,west,south,east
       else
         while( j != k )
            append center+radius*[j-th of north,west,south,east unit vectors]
            j += 1  (mod 4)
       return( bounding box of list )
   The following code implements this, with simple optimizations. *)

PROCEDURE Quadrant(x, y: LONGREAL): INTEGER;
BEGIN
  IF (x >= 0.0D0) & (y > 0.0D0) THEN RETURN 1
  ELSIF (x < 0.0D0) & (y >= 0.0D0) THEN RETURN 2
  ELSIF (x <= 0.0D0) & (y < 0.0D0) THEN RETURN 3
  ELSIF (x > 0.0D0) & (y <= 0.0D0) THEN RETURN 4
  ELSE RETURN 0
  END
END Quadrant;

(* start, end, center; assumes center isn't too far out *)
PROCEDURE ArcExtreme(x0, y0, x1, y1, xc, yc: LONGREAL);
  VAR r: LONGREAL; j, k: INTEGER;
BEGIN
  RoffOut.String("#start "); G(x0); RoffOut.Char(","); G(y0);
  RoffOut.String(", end "); G(x1); RoffOut.Char(","); G(y1);
  RoffOut.String(", ctr "); G(xc); RoffOut.Char(","); G(yc); RoffOut.Ln;
  y0 := -y0; y1 := -y1; yc := -yc;  (* troff's up is eric's down *)
  x0 := x0 - xc; y0 := y0 - yc;  (* move to center *)
  x1 := x1 - xc; y1 := y1 - yc;
  IF x0 < x1 THEN xmin := x0 ELSE xmin := x1 END;
  IF y0 < y1 THEN ymin := y0 ELSE ymin := y1 END;
  IF x0 > x1 THEN xmax := x0 ELSE xmax := x1 END;
  IF y0 > y1 THEN ymax := y0 ELSE ymax := y1 END;
  r := RoffReals.Double(CSqrt(RoffReals.Double(RoffReals.Double(x0 * x0)
    + RoffReals.Double(y0 * y0))));
  IF r > 0.0D0 THEN
    j := Quadrant(x0, y0);
    k := Quadrant(x1, y1);
    IF (j = k) & (RoffReals.Double(y1 * x0) < RoffReals.Double(x1 * y0)) THEN
      (* viewed as complex numbers, if Im(z1/z0)<0, arc is big *)
      IF xmin > -r THEN xmin := -r END; IF ymin > -r THEN ymin := -r END;
      IF xmax < r THEN xmax := r END; IF ymax < r THEN ymax := r END
    ELSE
      WHILE j # k DO
        CASE j OF
        | 1: IF ymax < r THEN ymax := r END  (* north *)
        | 2: IF xmin > -r THEN xmin := -r END  (* west *)
        | 3: IF ymin > -r THEN ymin := -r END  (* south *)
        | 4: IF xmax < r THEN xmax := r END  (* east *)
        ELSE
        END;
        j := j MOD 4 + 1
      END
    END
  END;
  xmin := xmin + xc; ymin := ymin + yc; ymin := -ymin;
  xmax := xmax + xc; ymax := ymax + yc; ymax := -ymax
END ArcExtreme;

(* getDy: where we are after a D'...', line its text from the "D";
   dx the motion across, maxv the high water mark *)
PROCEDURE GetDy(line-: ARRAY OF CHAR; VAR dx, maxv: INTEGER): INTEGER;
  VAR x, y, x1, y1: INTEGER; p: LONGINT; temp: S.String; ok: BOOLEAN;
BEGIN
  x := 0; y := 0; x1 := 0; y1 := 0;
  p := 2;  (* past the command letter *)
  IF line[1] = "l" THEN  (* line *)
    IF SInt(line, p, dx) & SInt(line, p, y) THEN END;
    maxv := y; RETURN y
  ELSIF line[1] = "a" THEN  (* arc *)
    IF SInt(line, p, x) & SInt(line, p, y) & SInt(line, p, x1)
        & SInt(line, p, y1) THEN
    END;
    dx := x1 - x;
    ArcExtreme(0, 0, x + x1, y + y1, x, y);  (* sets [xy][max|min] *)
    RoffOut.String("#arc bounds x "); G(xmin); RoffOut.String(", "); G(xmax);
    RoffOut.String("; y "); G(ymin); RoffOut.String(", "); G(ymax); RoffOut.Ln;
    maxv := Trunc(ymin + 0.5D0);
    RETURN y + y1
  ELSIF line[1] = "~" THEN  (* spline *)
    dx := 0; maxv := 0; y := 0;
    WHILE GetStr(line, p, temp) DO  (* the x value *)
      INC(dx, S.Atoi(temp^, 0));
      ok := GetStr(line, p, temp);  (* the y value *)
      IF ok THEN INC(y, S.Atoi(temp^, 0)) END;
      maxv := Max(maxv, y);  (* ok??? *)
      (* input is a single line; don't walk off its end *)
      IF ~ok OR (line[p] = 0AX) OR (line[p] = 0X) THEN RETURN y END
    END;
    RETURN y
  ELSIF line[1] = "c" THEN  (* circle *)
    IF SInt(line, p, dx) THEN END;
    maxv := Quot(dx, 2);  (* high water mark is ht/2 *)
    RETURN 0
  ELSIF line[1] = "e" THEN  (* ellipse *)
    IF SInt(line, p, dx) & SInt(line, p, y) THEN END;
    maxv := Quot(y, 2);  (* high water mark is ht/2 *)
    RETURN 0
  ELSE  (* weird stuff *)
    RETURN 0
  END
END GetDy;

PROCEDURE NewSlug(): Slug;
  VAR s: Slug;
BEGIN
  NEW(s);
  s.serialnum := 0; s.dp := 0; s.linenum := 0; s.font := 0; s.size := 0;
  s.seen := 0; s.ncol := 0; s.offset := 0; s.type := None; s.parm := 0;
  s.base := 0; s.hpos := 0; s.dv := 0; s.parm2 := 0; s.next := NIL;
  RETURN s
END NewSlug;

(* eofslug: the slug that ends a file's array *)
PROCEDURE EofSlug*(): Slug;
  VAR s: Slug;
BEGIN
  s := NewSlug();
  s.serialnum := serialnum;
  s.type := Eof;
  s.dp := inlen;
  RETURN s
END EofSlug;

(* The "x X" line's word w (line the rest of the line after "x X"):
   the slug's type and parameters set, TRUE if it is one *)
PROCEDURE Command(ret: Slug; line-: ARRAY OF CHAR; w: S.String; n: INTEGER;
    VAR str: S.String): BOOLEAN;
  VAR p: LONGINT; str2: S.String;
BEGIN
  str := w;
  IF w^ = "SP" THEN ret.type := Sp; ret.dv := n  (* paddable SPace of height n *)
  ELSIF w^ = "BS" THEN ret.type := Bs; ret.parm := n  (* >=n VBOXES on a page *)
  ELSIF w^ = "BF" THEN
    ret.type := Bf; ret.parm := n; ret.parm2 := n  (* n = pref center (as UF) *)
  ELSIF w^ = "US" THEN ret.type := Us; ret.parm := n
  ELSIF w^ = "UF" THEN
    (* n = preferred center; to select several, use several UF lines *)
    ret.type := Uf; ret.parm := n; ret.parm2 := n
  ELSIF w^ = "PT" THEN ret.type := Pt; ret.parm := n  (* Page Title *)
  ELSIF w^ = "BT" THEN ret.type := Bt; ret.parm := n  (* Bottom Title *)
  ELSIF w^ = "END" THEN ret.type := End; ret.parm := n
  ELSIF w^ = "TM" THEN ret.type := Tm; ret.dv := 0  (* Terminal Message *)
  ELSIF w^ = "COORD" THEN ret.type := Coord; ret.dv := 0  (* page COORDinates *)
  ELSIF w^ = "NE" THEN ret.type := Ne; ret.dv := n  (* if < n units left *)
  ELSIF w^ = "MC" THEN  (* Multiple Columns *)
    ret.type := Mc;
    p := 0;
    IF SWord(line, p, str) & SInt(line, p, curNcol) & SInt(line, p, curOffset) THEN
    END;
    ret.ncol := curNcol; ret.offset := curOffset
  ELSIF w^ = "CMD" THEN  (* CoMmaNd *)
    ret.type := Cmd;
    p := 0;
    IF SWord(line, p, str2) & SWord(line, p, str) THEN END;
    IF str^ = "FC" THEN ret.parm := FC  (* Freeze 2-Col *)
    ELSIF str^ = "FL" THEN ret.parm := FL  (* FLush *)
    ELSIF str^ = "BP" THEN ret.parm := BP  (* Break Page *)
    ELSE Msg("unknown command "); MsgStr(str^); MsgChar(0AX); Warning
    END
  ELSIF w^ = "PARM" THEN  (* PARaMeter *)
    ret.type := Parm;
    p := 0;
    IF SWord(line, p, str2) & SWord(line, p, str) & SInt(line, p, ret.parm2) THEN
    END;
    IF str^ = "NP" THEN ret.parm := NP  (* New Page *)
    ELSIF str^ = "FO" THEN ret.parm := FO  (* FOoter *)
    ELSIF str^ = "PL" THEN ret.parm := PL  (* Page Length *)
    ELSIF str^ = "MF" THEN ret.parm := MF  (* MinFull *)
    ELSIF str^ = "CT" THEN ret.parm := CT  (* ColTol *)
    ELSIF str^ = "WARN" THEN ret.parm := WARN  (* WARNings? *)
    ELSIF str^ = "DBG" THEN ret.parm := DBG  (* DeBuG *)
    ELSE Msg("unknown parameter "); MsgStr(str^); MsgChar(0AX); Warning
    END
  ELSE
    RETURN FALSE
  END;
  RETURN TRUE
END Command;

(* getslug: the next slug of the input *)
PROCEDURE GetSlug*(): Slug;
  VAR ret: Slug; firstV, firstH, maxV, ocurV, mxv, dx, sawD, c, m, n, sign,
    isize, start, i: INTEGER; line, w, str: S.String; p: LONGINT;
    dline: S.String; num: ARRAY 64 OF CHAR;
BEGIN
  firstV := 0; firstH := 0; maxV := curV; ocurV := curV; mxv := 0; dx := 0;
  sawD := 0;  (* > 0 if have seen D... *)
  ret := NewSlug();
  ret.serialnum := serialnum; INC(serialnum);
  ret.type := Vbox;  (* use the same as last by default *)
  ret.dv := curV - baseV;
  ret.hpos := curH;
  ret.font := curFont;
  ret.size := curSize;
  ret.dp := inlen;
  ret.ncol := curNcol;
  ret.offset := curOffset;
  ret.linenum := linenum;  (* might be low *)

  LOOP
    n := 0; m := 0;
    c := Getc();
    IF c = Eof THEN
      ret.type := Eof;
      ret.dv := 0;
      IF baseadj # 0 THEN
        RoffOut.String("# adjusted "); Int(baseadj); RoffOut.String(" bases"); RoffOut.Ln
      END;
      RoffOut.String("# "); Int(inlen); RoffOut.String(" characters, ");
      Int(linenum); RoffOut.String(" lines"); RoffOut.Ln;
      RETURN ret
    END;
    CASE CHR(c) OF
    | "V":
      IF ScanInt(n) THEN END;
      IF firstV = 0 THEN
        ret.dv := n - baseV;
        baseV := n
      ELSE
        Addc(ORD("v")); AddInt(n - curV)
      END;
      INC(firstV);
      curV := n;
      maxV := Max(maxV, curV)
    | "H":  (* absolute H motion *)
      IF ScanInt(n) THEN END;
      IF firstH = 0 THEN
        ret.hpos := n
      ELSE
        Addc(ORD("h")); AddInt(n - curH)
      END;
      INC(firstH);
      curH := n
    | "h":  (* relative H motion *)
      Addc(c);
      sign := 1;
      c := Getc();
      IF c = ORD("-") THEN Addc(c); sign := -1; c := Getc() END;
      n := 0;
      WHILE IsDigit(c) DO Addc(c); n := 10 * n + c - ORD("0"); c := Getc() END;
      curH := curH + n * sign;
      Ungetc(c)
    | "x":  (* device control: x ... *)
      Addc(c);
      AddLine(line);
      INC(linenum);
      IF (line[0] = " ") & (line[1] = "X") THEN  (* x X ... *)
        w := S.New(""); p := 2;
        IF ~(SWord(line^, p, w) & SInt(line^, p, n)) THEN n := 0 END;
        dline := S.Sub(line^, 2, S.Length(line^) - 2);
        IF Command(ret, dline^, w, n, str) THEN
          IF firstV > 0 THEN
            Msg("weird x X "); MsgStr(str^); MsgStr(" in mid-VBOX"); MsgChar(0AX);
            Warning
          END;
          LOOP
            c := Getc(); Ungetc(c);
            IF c # ORD("+") THEN EXIT END;
            AddLine(line);
            INC(linenum)
          END;
          RETURN ret
        END
      END
    | "n":  (* end of line *)
      IF ScanInt(n) & ScanInt(m) THEN END;
      ret.parm2 := n;  (* ht *)
      ret.base := m;
      c := Getc();  (* newline *)
      INC(linenum);
      Addc(ORD("n")); AddInt(ret.parm2); Addc(ORD(" ")); AddInt(ret.base);
      Addc(0AH);
      IF firstV = 0 THEN baseV := curV END;
      INC(firstV);
      (* older incarnations of this program used ret.base in
         complicated and unreliable ways; example: if ret.ht + ret.base
         < ret.dv, ret.base = 0. This was meant to avoid double-counting
         the space around displayed equations; it didn't work. Now, we
         believe ret.base = 0, otherwise we give it a value we have
         computed. *)
      IF (ret.base = 0) & (sawD = 0) THEN RETURN ret END;  (* don't fiddle 0-bases *)
      IF ret.base # maxV - baseV THEN
        ret.base := maxV - baseV;
        INC(baseadj)
      END;
      IF ret.type # Vbox THEN
        Msg(""); MsgType(ret); MsgStr(" slug (type "); MsgInt(ret.type);
        MsgStr(") has base = "); MsgInt(ret.base); MsgChar(0AX); Warning
      END;
      RETURN ret
    | "p":  (* new page *)
      IF ScanInt(n) THEN END;
      ret.type := Page;
      curV := 0; baseV := 0; ret.dv := 0;
      ret.parm := n;  (* just in case someone needs it *)
      RETURN ret
    | "s":  (* size change snnn *)
      IF ScanInt(isize) THEN ELSE isize := 0 END;
      IF isize = -23 THEN
        ScanReal(curSize);
        RoffReals.G(curSize, num); Adds("s-23 "); Adds(num); Addc(0AH)
      ELSE
        curSize := SHORT(LONG(isize));
        Addc(ORD("s")); AddInt(isize); Addc(0AH)
      END
    | "f":  (* font fnnn *)
      IF ScanInt(n) THEN curFont := n END;
      Addc(ORD("f")); AddInt(curFont); Addc(0AH)
    | 0AX:
      INC(linenum);
      Addc(c)
    | " ":
      Addc(c)
    | "0".."9":  (* two motion digits plus a character *)
      Addc(c);
      n := c - ORD("0");
      c := Getc();
      IF c # Eof THEN Addc(c) END;
      curH := curH + 10 * n + c - ORD("0");
      AddUtf;
      IF firstV = 0 THEN baseV := curV END;
      INC(firstV)
    | "c":  (* single character *)
      Addc(c);
      AddUtf;
      IF firstV = 0 THEN baseV := curV END;
      INC(firstV)
    | "C", "N":  (* Cxyz\n, Nnnn\n *)
      Addc(c);
      REPEAT c := Getc(); IF c # Eof THEN Addc(c) END
      UNTIL (c = ORD(" ")) OR (c = 0AH) OR (c = Eof);
      IF firstV = 0 THEN baseV := curV END;
      INC(firstV);
      INC(linenum)
    | "D":  (* draw function: D.*\n *)
      INC(sawD);
      start := inlen;  (* where the D starts *)
      Addc(c);
      REPEAT c := Getc(); IF c # Eof THEN Addc(c) END
      UNTIL (c = 0AH) OR (c = Eof);
      IF firstV = 0 THEN baseV := curV END;
      INC(firstV);
      ocurV := curV; mxv := 0; dx := 0;
      dline := S.Sub(inbuf^, start, inlen - start);
      curV := curV + GetDy(dline^, dx, mxv);  (* figure out how big it is *)
      maxV := Max(Max(maxV, curV), ocurV + mxv);
      curH := curH + dx;
      INC(linenum)
    | "v":  (* relative vertical vnnn *)
      Addc(c);
      IF firstV = 0 THEN baseV := curV END;
      INC(firstV);
      sign := 1;
      c := Getc();
      IF c = ORD("-") THEN Addc(c); sign := -1; c := Getc() END;
      n := 0;
      WHILE IsDigit(c) DO Addc(c); n := 10 * n + c - ORD("0"); c := Getc() END;
      Ungetc(c);
      curV := curV + n * sign;
      maxV := Max(maxV, curV);
      Addc(0AH)
    | "w":  (* word space *)
      Addc(c)
    | "#":  (* comment *)
      Addc(c);
      REPEAT c := Getc(); IF (c # Eof) & (c # 0AH) THEN Addc(c) END
      UNTIL (c = 0AH) OR (c = Eof);
      Addc(0AH);
      INC(linenum)
    ELSE
      (* "%o %c (%50.50s)": the last 50 bytes added, to a NUL, padded
         on the left to 50 *)
      Msg("unknown input character ");
      w := S.New(""); NEW(w, 8); i := 0; m := c;
      REPEAT w[i] := CHR(ORD("0") + m MOD 8); INC(i); m := m DIV 8 UNTIL m = 0;
      WHILE i > 0 DO DEC(i); MsgChar(w[i]) END;
      MsgChar(" "); MsgChar(CHR(c)); MsgStr(" (");
      start := Max(inlen - 50, 0); n := start;
      WHILE (n < inlen) & (inbuf[n] # 0X) DO INC(n) END;
      FOR i := 1 TO 50 - (n - start) DO MsgChar(" ") END;
      FOR i := start TO n - 1 DO MsgChar(inbuf[i]) END;
      MsgStr(")"); MsgChar(0AX); Warning
    END
  END
END GetSlug;

(* wherebuf: the bytes of text so far *)
PROCEDURE Where*(): INTEGER;
BEGIN
  RETURN inlen
END Where;

BEGIN
  progname := S.New("pm");
  linenum := 0; wantwarn := FALSE; dbg := 0;
  pn := 0; userpn := 0; pagetop := 0; pagebot := 0; physbot := 0;
  NEW(inbuf, 65536); inlen := 0;
  input := S.New(""); inputLen := 0; inputPos := 0;
  serialnum := 0; baseV := 0; curV := 0; curH := 0; curFont := 0; curSize := 0;
  baseadj := 0; curNcol := 1; curOffset := 0; numout := 0;
  xmin := 0; ymin := 0; xmax := 0; ymax := 0
END PmSlug.
