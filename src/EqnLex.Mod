MODULE EqnLex;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* EqnLex: eqn's lexer, its names, and the commands it carries out
   itself (define, delim, gsize, gfont).

   Ported from heirloom-doctools' eqn/lex.c (yylex, getstr, cstr,
   define, delim, include), eqn/lookup.c (the tables of keywords,
   reserved words and definitions), eqn/size.c (globsize) and eqn/font.c
   (globfont), at 2e9b0c6, under their licence, the Regents of the
   University of California's (LICENSE.d/BERKELEY.LICENSE). Their
   headers:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "lex.c	1.6	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)lex.c	1.7 (gritter) 11/21/07

	Changes Copyright (c) 2014 Carsten Kunze (carsten.kunze at arcor.de)

   What the C does, which this keeps:
   - A token's text is in one buffer, token, which every token read
     writes again, define's name and definition too: the value of a
     CONTIG or QTEXT is that buffer, not a copy, so an action that
     runs after the parser has read the next token sees that token's
     text, as the C's does.
   - A definition is pushed back between spaces and read again, so it
     may hold keywords and other definitions; the pushback's limit,
     300 bytes, is checked only before each definition is pushed.
   - ".EN" is a keyword whose code is EOF, and so is the right
     delimiter: either ends the equation. getstr finds ".EN" also as
     ". EN" or ".  EN", and gives back what follows a "." that isn't
     ".EN" to be read again.
   - ndefine is a define that is skipped, tdefine a define, in troff's
     eqn, and the other way round in neqn; include says it isn't implemented and goes on.

   What it fixes (decision 11): a token or quoted string longer than
   its buffer, which the C writes past the end of (getstr's check
   counts the bytes read, not those stored, and a backslash stores
   two), goes on into a larger buffer until the C's check stops it;
   the message about a token too long shows what was read of it, not
   the byte after it in the buffer. *)

IMPORT EqnIo, EqnTables, RoffReals, RoffStrings;

CONST
  Ssize = 400;  (* SSIZE: a token's length *)
  TableSize = 100;  (* TBLSIZE *)

  (* getstr's states *)
  Ini = 0; Oth = 1; Sp = 2; C1 = 3; C2 = 4; Pb = 5;

TYPE
  String = EqnIo.String;

  (* a token's value, YYSTYPE: the C's is a union of the two, so only
     the one last set means anything *)
  Value* = RECORD
    token*: INTEGER;
    str*: String
  END;

  Entry = POINTER TO EntryDesc;
  EntryDesc = RECORD
    name: String;
    defn: String;  (* a reserved word's or definition's text *)
    code: INTEGER;  (* a keyword's token *)
    next: Entry
  END;

  Table = ARRAY TableSize OF Entry;

VAR
  lval*: Value;  (* yylval *)
  token: String;  (* the token's text, shared by every token *)
  keytbl, restbl, deftbl: Table;

(* --- the tables --- *)

PROCEDURE Hash(name-: ARRAY OF CHAR): INTEGER;
  VAR h, i: INTEGER;
BEGIN
  h := 0; i := 0;
  WHILE (i < LEN(name)) & (name[i] # 0X) DO INC(h, ORD(name[i])); INC(i) END;
  RETURN h MOD TableSize
END Hash;

(* lookup: name's entry in tbl, or NIL *)
PROCEDURE Find(VAR tbl: Table; name-: ARRAY OF CHAR): Entry;
  VAR e: Entry;
BEGIN
  e := tbl[Hash(name)];
  WHILE (e # NIL) & ~RoffStrings.Equal(e.name^, name) DO e := e.next END;
  RETURN e
END Find;

(* lookup with a definition: name installed in tbl, or its entry given
   the new one *)
PROCEDURE Install(VAR tbl: Table; name-, defn-: ARRAY OF CHAR;
    code: INTEGER);
  VAR e: Entry; h: INTEGER;
BEGIN
  e := Find(tbl, name);
  IF e = NIL THEN
    NEW(e); e.name := RoffStrings.New(name);
    h := Hash(name); e.next := tbl[h]; tbl[h] := e
  END;
  e.defn := RoffStrings.New(defn); e.code := code
END Install;

(* a reserved word's text, for text, or NIL *)
PROCEDURE Reserved*(name-: ARRAY OF CHAR): String;
  VAR e: Entry;
BEGIN
  e := Find(restbl, name);
  IF e = NIL THEN RETURN NIL ELSE RETURN e.defn END
END Reserved;

PROCEDURE Key(name-: ARRAY OF CHAR; code: INTEGER);
BEGIN
  Install(keytbl, name, "", code)
END Key;

PROCEDURE Res(name-, defn-: ARRAY OF CHAR);
BEGIN
  Install(restbl, name, defn, 0)
END Res;

(* init_tbl: the keywords and reserved words, troff's or, after
   EqnIo.SetNeqn, neqn's, which differ in which of tdefine and ndefine
   is skipped and in six reserved words a terminal can't set as troff
   does *)
PROCEDURE InitTables*;
  VAR approx: ARRAY 8 OF CHAR;
BEGIN
  Key("sub", EqnTables.SUB); Key("sup", EqnTables.SUP);
  Key(".EN", EqnIo.Eof);
  Key("from", EqnTables.FROM); Key("to", EqnTables.UPTO);
  Key("sum", EqnTables.SUM); Key("hat", EqnTables.HAT);
  Key("vec", EqnTables.VEC); Key("dyad", EqnTables.DYAD);
  Key("dot", EqnTables.DOT); Key("dotdot", EqnTables.DOTDOT);
  Key("bar", EqnTables.BAR); Key("tilde", EqnTables.TILDE);
  Key("under", EqnTables.UNDER); Key("prod", EqnTables.PROD);
  Key("int", EqnTables.INT); Key("integral", EqnTables.INT);
  Key("union", EqnTables.UNION); Key("inter", EqnTables.INTER);
  Key("pile", EqnTables.PILE); Key("lpile", EqnTables.LPILE);
  Key("cpile", EqnTables.CPILE); Key("rpile", EqnTables.RPILE);
  Key("over", EqnTables.OVER); Key("sqrt", EqnTables.SQRT);
  Key("above", EqnTables.ABOVE); Key("size", EqnTables.SIZE);
  Key("font", EqnTables.FONT); Key("fat", EqnTables.FAT);
  Key("roman", EqnTables.ROMAN); Key("italic", EqnTables.ITALIC);
  Key("bold", EqnTables.BOLD); Key("left", EqnTables.LEFT);
  Key("right", EqnTables.RIGHT); Key("delim", EqnTables.DELIM);
  Key("define", EqnTables.DEFINE);
  IF EqnIo.neqn THEN
    Key("tdefine", EqnTables.TDEFINE); Key("ndefine", EqnTables.DEFINE)
  ELSE
    Key("tdefine", EqnTables.DEFINE); Key("ndefine", EqnTables.NDEFINE)
  END;
  Key("gsize", EqnTables.GSIZE); Key(".gsize", EqnTables.GSIZE);
  Key("gfont", EqnTables.GFONT); Key("include", EqnTables.INCLUDE);
  Key("up", EqnTables.UP); Key("down", EqnTables.DOWN);
  Key("fwd", EqnTables.FWD); Key("back", EqnTables.BACK);
  Key("mark", EqnTables.MARK); Key("lineup", EqnTables.LINEUP);
  Key("matrix", EqnTables.MATRIX); Key("col", EqnTables.COL);
  Key("lcol", EqnTables.LCOL); Key("ccol", EqnTables.CCOL);
  Key("rcol", EqnTables.RCOL);

  Res(">=", "\(>="); Res("<=", "\(<="); Res("==", "\(==");
  Res("!=", "\(!="); Res("+-", "\(+-"); Res("->", "\(->");
  Res("<-", "\(<-"); Res("inf", "\(if"); Res("infinity", "\(if");
  Res("partial", "\(pd"); Res("half", "\f1\(12\fP");
  Res("prime", "\f1\(fm\fP"); Res("dollar", "\f1$\fP");
  Res("nothing", ""); Res("times", "\(mu"); Res("del", "\(gr");
  Res("grad", "\(gr");
  IF EqnIo.neqn THEN
    Res("<<", "<<"); Res(">>", ">>");
    (* "~", a backspace, and "~" half a line down: two tildes stacked *)
    approx := "~ \d~\u"; approx[1] := 08X;
    Res("approx", approx);
    Res("cdot", "\v'-.5'.\v'.5'");
    Res("...", "..."); Res(",...,", ",...,")
  ELSE
    Res("<<", "<\h'-.3m'<"); Res(">>", ">\h'-.3m'>");
    Res("approx", "\v'-.2m'\z\(ap\v'.25m'\(ap\v'-.05m'");
    Res("cdot", "\v'-.3m'.\v'.3m'");
    Res("...", "\v'-.3m'\ .\ .\ .\ \v'.3m'");
    Res(",...,", ",\ .\ .\ .\ ,\|")
  END;
  Res("alpha", "\(*a"); Res("ALPHA", "\(*A");
  Res("beta", "\(*b"); Res("BETA", "\(*B");
  Res("gamma", "\(*g"); Res("GAMMA", "\(*G");
  Res("delta", "\(*d"); Res("DELTA", "\(*D");
  Res("epsilon", "\(*e"); Res("EPSILON", "\(*E");
  Res("omega", "\(*w"); Res("OMEGA", "\(*W");
  Res("lambda", "\(*l"); Res("LAMBDA", "\(*L");
  Res("mu", "\(*m"); Res("MU", "\(*M");
  Res("nu", "\(*n"); Res("NU", "\(*N");
  Res("theta", "\(*h"); Res("THETA", "\(*H");
  Res("phi", "\(*f"); Res("PHI", "\(*F");
  Res("pi", "\(*p"); Res("PI", "\(*P");
  Res("sigma", "\(*s"); Res("SIGMA", "\(*S");
  Res("xi", "\(*c"); Res("XI", "\(*C");
  Res("zeta", "\(*z"); Res("ZETA", "\(*Z");
  Res("iota", "\(*i"); Res("IOTA", "\(*I");
  Res("eta", "\(*y"); Res("ETA", "\(*Y");
  Res("kappa", "\(*k"); Res("KAPPA", "\(*K");
  Res("rho", "\(*r"); Res("RHO", "\(*R");
  Res("tau", "\(*t"); Res("TAU", "\(*T");
  Res("omicron", "\(*o"); Res("OMICRON", "\(*O");
  Res("upsilon", "\(*u"); Res("UPSILON", "\(*U");
  Res("psi", "\(*q"); Res("PSI", "\(*Q");
  Res("chi", "\(*x"); Res("CHI", "\(*X");
  Res("and", "\f1and\fP"); Res("for", "\f1for\fP");
  Res("if", "\f1if\fP"); Res("Re", "\f1Re\fP"); Res("Im", "\f1Im\fP");
  Res("sin", "\f1sin\fP"); Res("cos", "\f1cos\fP");
  Res("tan", "\f1tan\fP"); Res("sec", "\f1sec\fP");
  Res("csc", "\f1csc\fP"); Res("arc", "\f1arc\fP");
  Res("asin", "\f1asin\fP"); Res("acos", "\f1acos\fP");
  Res("atan", "\f1atan\fP"); Res("asec", "\f1asec\fP");
  Res("acsc", "\f1acsc\fP"); Res("sinh", "\f1sinh\fP");
  Res("coth", "\f1coth\fP"); Res("tanh", "\f1tanh\fP");
  Res("cosh", "\f1cosh\fP"); Res("lim", "\f1lim\fP");
  Res("log", "\f1log\fP"); Res("max", "\f1max\fP");
  Res("min", "\f1min\fP"); Res("ln", "\f1ln\fP");
  Res("exp", "\f1exp\fP"); Res("det", "\f1det\fP")
END InitTables;

(* --- buffers --- *)

(* s[i] := ch, s made larger if it must be *)
PROCEDURE Put(VAR s: String; i: INTEGER; ch: CHAR);
  VAR b: String; j: INTEGER;
BEGIN
  IF i >= LEN(s^) THEN
    NEW(b, 2 * LEN(s^));
    FOR j := 0 TO SHORT(LEN(s^)) - 1 DO b[j] := s[j] END;
    s := b
  END;
  s[i] := ch
END Put;

(* the byte c, as a char stores it *)
PROCEDURE Byte(c: INTEGER): CHAR;
BEGIN
  RETURN CHR(c MOD 100H)
END Byte;

(* a message about s[0 .. len-1], the first 20 bytes of it ("%.20s") *)
PROCEDURE TooLong(a-: ARRAY OF CHAR; VAR s: String; len: INTEGER;
    b-: ARRAY OF CHAR);
  VAR c: String;
BEGIN
  Put(s, len, 0X);
  c := EqnIo.Clip(s^, 20);
  EqnIo.Error(EqnIo.Fatal, a, c^, b)
END TooLong;

(* --- reading --- *)

(* getstr: the next word into s, at most n bytes read; TRUE if it was
   ".EN" (or ". EN"). A word ends at a blank (unless it began with "."
   and only blanks follow it), a newline, a brace, a quote, "~", "^" or
   the right delimiter. *)
PROCEDURE GetStr(VAR s: String; n: INTEGER): BOOLEAN;
  VAR c, p, st: INTEGER; stop: BOOLEAN;
BEGIN
  p := 0; st := Ini;
  REPEAT c := EqnIo.Gtc() UNTIL (c # ORD(" ")) & (c # 0AH);
  IF c = EqnIo.Eof THEN
    Put(s, 0, 0X); lval.str := s; RETURN FALSE
  END;
  stop := FALSE;
  (* the end of the input ends a word too, as in GNU eqn: the C reads
     it into the word, so ".EN" with no newline is "too long" (the
     user's #1b, 2026-12-13) *)
  WHILE ~stop & (((c # ORD(" ")) & (c # 9)) OR (st = Sp)) & (c # 0AH) &
      (c # EqnIo.Eof) &
      (c # ORD("{")) & (c # ORD("}")) & (c # ORD('"')) & (c # ORD("~")) &
      (c # ORD("^")) & ~EqnIo.AtRight(c) DO
    IF c = ORD("\") THEN
      c := EqnIo.Gtc();
      IF c # ORD('"') THEN Put(s, p, "\"); INC(p) END
    END;
    IF c = EqnIo.Eof THEN stop := TRUE  (* after a backslash (#1b) *)
    ELSE
      CASE st OF
      | Ini: IF c = ORD(".") THEN st := Sp ELSE st := Oth END
      | Sp:
        IF c = ORD("E") THEN st := C1
        ELSIF (c # ORD(" ")) & (c # 9) THEN st := Pb
        END
      | C1: IF c = ORD("N") THEN st := C2 ELSE st := Pb END
      | C2: st := Pb
      | Oth, Pb:
      END;
      Put(s, p, Byte(c)); INC(p);
      IF st = Pb THEN stop := TRUE
      ELSE
        DEC(n);
        IF n <= 0 THEN TooLong("token ", s, p, "... too long") END;
        c := EqnIo.Gtc()
      END
    END
  END;
  IF stop THEN
  ELSIF (c = ORD("{")) OR (c = ORD("}")) OR (c = ORD('"')) OR
      (c = ORD("~")) OR (c = ORD("^")) OR (c = 9) THEN
    EqnIo.Putbak(c)
  ELSIF (c # ORD(" ")) & (c # 0AH) & (c # EqnIo.Eof) THEN
    (* the loop ended at the right delimiter, read whole *)
    EqnIo.PutbakRight
  END;
  (* TF: a "." that didn't make ".EN" is one byte; the rest is read
     again *)
  IF (st = Sp) OR (st = C1) OR (st = Pb) THEN
    WHILE p > 1 DO DEC(p); EqnIo.Putbak(EqnIo.Signed(s[p])) END
  END;
  Put(s, p, 0X);
  lval.str := s;
  RETURN st = C2
END GetStr;

(* cstr: the next word into s, or with quote a string between the first
   non-blank byte and the next like it; TRUE if it is maxs bytes long,
   or (with no quote) the line ends first. The end of the input is
   fatal. *)
PROCEDURE Cstr(VAR s: String; quote: BOOLEAN; maxs: INTEGER): BOOLEAN;
  VAR del, c, i: INTEGER;
BEGIN
  Put(s, 0, 0X);
  REPEAT del := EqnIo.Gtc() UNTIL (del # ORD(" ")) & (del # 9);
  IF quote THEN
    i := 0;
    LOOP
      c := EqnIo.Gtc();
      IF (c = del) OR (c = EqnIo.Eof) THEN EXIT END;
      Put(s, i, Byte(c)); INC(i);
      IF i >= maxs THEN RETURN TRUE END
    END
  ELSE
    IF del = 0AH THEN RETURN TRUE END;
    Put(s, 0, Byte(del)); i := 1;
    LOOP
      c := EqnIo.Gtc();
      IF (c = ORD(" ")) OR (c = 9) OR (c = 0AH) OR (c = EqnIo.Eof) THEN
        EXIT
      END;
      Put(s, i, Byte(c)); INC(i);
      IF i >= maxs THEN RETURN TRUE END
    END
  END;
  Put(s, i, 0X);
  IF c = EqnIo.Eof THEN
    TooLong("Unexpected end of input at ", s, i, "")
  END;
  RETURN FALSE
END Cstr;

(* define: "define name 'text'" installs name; ndefine's are skipped *)
PROCEDURE Define(type: INTEGER);
  VAR name: String; b: BOOLEAN;
BEGIN
  b := GetStr(token, Ssize);
  IF type # EqnTables.DEFINE THEN
    b := Cstr(token, TRUE, Ssize)
  ELSE
    name := RoffStrings.New(token^);
    IF Cstr(token, TRUE, Ssize) THEN
      TooLong("Unterminated definition at ", token, Ssize, "")
    END;
    Install(deftbl, name^, token^, 0);
    IF EqnIo.dbg THEN
      EqnIo.Str(".	name "); EqnIo.Str(name^); EqnIo.Str(" defined as ");
      EqnIo.Str(token^); EqnIo.Ln
    END
  END
END Define;

(* delim: the in-line delimiters, "delim $$", or none, "delim off" *)
PROCEDURE Delim;
BEGIN
  EqnIo.eqnreg := 0;
  IF Cstr(token, FALSE, Ssize) THEN
    TooLong("Bizarre delimiters at ", token, Ssize, "")
  END;
  EqnIo.SetDelimiters(token^, 0)
END Delim;

(* globsize: "gsize n", the size of each equation from now *)
PROCEDURE GlobSize;
  VAR temp: String; b: BOOLEAN; g: REAL;
BEGIN
  NEW(temp, 20);
  b := GetStr(temp, 20);
  g := EqnIo.gsize;
  IF temp[0] = "+" THEN g := SHORT(LONG(g) + EqnIo.Atof(temp^, 1))
  ELSIF temp[0] = "-" THEN g := SHORT(LONG(g) - EqnIo.Atof(temp^, 1))
  ELSE g := SHORT(EqnIo.Atof(temp^, 0))
  END;
  EqnIo.gsize := g;
  EqnIo.eqnreg := 0;
  EqnIo.Setps(g);
  EqnIo.ps := g;
  IF g >= 12 THEN EqnIo.deltaps := RoffReals.Single(g / 4)
  ELSE EqnIo.deltaps := RoffReals.Single(g / 3)
  END;
  IF g = EqnIo.Trunc(g) THEN EqnIo.deltaps := EqnIo.Trunc(EqnIo.deltaps) END
END GlobSize;

(* globfont: "gfont f", the font of each equation from now *)
PROCEDURE GlobFont;
  VAR temp: String; b: BOOLEAN; f: INTEGER;
BEGIN
  NEW(temp, 20);
  b := GetStr(temp, 20);
  EqnIo.eqnreg := 0;
  f := EqnIo.Signed(temp[0]);
  IF (f = ORD("r")) OR (f = ORD("R")) THEN f := EqnIo.Rom
  ELSIF (f = ORD("i")) OR (f = ORD("I")) THEN f := EqnIo.ital
  ELSIF (f = ORD("b")) OR (f = ORD("B")) THEN f := EqnIo.bld
  END;
  EqnIo.gfont := f;
  EqnIo.Str(".ft "); EqnIo.Chr(f); EqnIo.Ln;
  EqnIo.ft := f
END GlobFont;

(* yylex: the next token's code, its value in lval *)
PROCEDURE Lex*(): INTEGER;
  VAR c, sp: INTEGER; e: Entry; clip: String;
BEGIN
  LOOP
    REPEAT c := EqnIo.Gtc() UNTIL (c # ORD(" ")) & (c # 0AH);
    lval.token := c; lval.str := NIL;
    IF c = EqnIo.Eof THEN RETURN EqnIo.Eof
    ELSIF c = ORD("~") THEN RETURN EqnTables.SPACE
    ELSIF c = ORD("^") THEN RETURN EqnTables.THIN
    ELSIF c = 9 THEN RETURN EqnTables.TAB
    ELSIF (c = ORD("{")) OR (c = ORD("}")) THEN RETURN c
    ELSIF c = ORD('"') THEN
      sp := 0;
      LOOP
        c := EqnIo.Gtc();
        IF (c = ORD('"')) OR (c = 0AH) THEN EXIT END;
        IF c = ORD("\") THEN
          c := EqnIo.Gtc();
          IF c # ORD('"') THEN Put(token, sp, "\"); INC(sp) END
        END;
        Put(token, sp, Byte(c)); INC(sp);
        IF sp >= Ssize THEN
          TooLong("quoted string ", token, sp, "... too long")
        END
      END;
      Put(token, sp, 0X);
      lval.str := token;
      IF c = 0AH THEN
        clip := EqnIo.Clip(token^, 20);
        EqnIo.Error(EqnIo.NotFatal, 'missing " in ', clip^, "")
      END;
      RETURN EqnTables.QTEXT
    END;
    IF EqnIo.AtRight(c) THEN RETURN EqnIo.Eof END;

    EqnIo.Putbak(c);
    IF GetStr(token, Ssize) THEN RETURN EqnIo.Eof END;
    IF EqnIo.dbg THEN
      EqnIo.Str(".	lex token = |"); EqnIo.Str(token^); EqnIo.Str("|");
      EqnIo.Ln
    END;
    e := Find(deftbl, token^);
    IF e # NIL THEN
      EqnIo.Putbak(ORD(" ")); EqnIo.Pbstr(e.defn^); EqnIo.Putbak(ORD(" "));
      IF EqnIo.dbg THEN
        EqnIo.Str(".	found "); EqnIo.Str(token^); EqnIo.Str("|=");
        EqnIo.Str(e.defn^); EqnIo.Str("|"); EqnIo.Ln
      END
    ELSE
      e := Find(keytbl, token^);
      IF e = NIL THEN
        IF EqnIo.dbg THEN
          EqnIo.Str(".	"); EqnIo.Str(token^); EqnIo.Str(" is not a keyword");
          EqnIo.Ln
        END;
        RETURN EqnTables.CONTIG
      ELSIF (e.code = EqnTables.DEFINE) OR (e.code = EqnTables.NDEFINE) OR
          (e.code = EqnTables.TDEFINE) THEN
        Define(e.code)
      ELSIF e.code = EqnTables.DELIM THEN Delim
      ELSIF e.code = EqnTables.GSIZE THEN GlobSize
      ELSIF e.code = EqnTables.GFONT THEN GlobFont
      ELSIF e.code = EqnTables.INCLUDE THEN
        EqnIo.Error(EqnIo.NotFatal, "Include not yet implemented", "", "")
      ELSE
        RETURN e.code
      END
    END
  END
END Lex;

BEGIN
  NEW(token, Ssize + 2);
  token[0] := 0X;
  lval.token := 0; lval.str := NIL
END EqnLex.
