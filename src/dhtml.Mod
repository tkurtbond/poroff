MODULE dhtml;
(*
 * Copyright (c) 2015, Carsten Kunze
 * All rights reserved.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are met:
 *
 * 1. Redistributions of source code must retain the above copyright notice,
 *    this list of conditions and the following disclaimer.
 *
 * 2. Redistributions in binary form must reproduce the above copyright notice,
 *    this list of conditions and the following disclaimer in the documentation
 *    and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
 * AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
 * LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
 * CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
 * SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
 * INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
 * CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
 * ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
 * POSSIBILITY OF SUCH DAMAGE.
 *)
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* dhtml: troff -Thtml's ditroff, on standard input, as HTML5, on
   standard output. Characters become text or the HTML that devhtml's
   CHAR file gives them, fonts and sizes <span>s, horizontal motions
   empty inline blocks, new lines <br> or, with space between them, an
   empty <p> of that height, and \X'Link', \X'ULink' and \X'Anchor'
   links and their targets.

   Ported from heirloom-doctools' troff/troff.d/dhtml (main.c,
   dhtml.l, tr_out.c, char.c, lib.c), at 2e9b0c6, under its licence,
   the BSD 2-Clause licence above. bst.c's trees are lists here.

   The scanner is dhtml.l's, written out by hand (#7a, Phase 16.2,
   chunk 3): at each place the rule that matches the most input is
   taken, the first written of those that match as much, and in the
   states after "x " (X and those it leads to) a byte no rule matches
   is copied to the HTML, as flex's default rule copies it. So:
   - "c" and a byte (any but a newline) is that character; two digits
     and a byte the same (the motion is not read); "C" and a name a
     named character; "N" and a number a numbered one.
   - "w" is a space; "h" a motion; "V" a new line or a gap; "n" ends a
     line; "f" and "s" change the font and size; "x font", "x T",
     "x res" and "x X" are read. "H", "p" and "D" are passed over;
     "v" is "Ignore v <n>"; any other byte "Ignore '<byte>'".
   - In "x X", a line not begun with "A" or "L" is passed over, to its
     end; one begun with "A" or "L" that is not one of the rules
     (Anchor, Link, LC_TYPE) has its first byte copied and the rest
     passed over. After "x ", a newline (no word) passes over the next
     line.

   What the C does, which this keeps:
   - Text is set in a <span> for its font and one for its size, closed
     when either changes; R and S have no font span, size 10 no size
     span.
   - `` and '' become &ldquo; and &rdquo;; a ` or ' is held until the
     next character shows whether it is one of a pair. A motion (h)
     doesn't put it out first, so its span comes before it.
   - The widths of motions are in points, a twentieth of troff's units,
     less a tenth of the size for each character and space since the
     last (hdec), as if each were half the size wide.
   - "Unknown font", "Unknown font name", "Unknown character name" and
     the wrong device are warned of, named by the command as it was
     run. A key twice in CHAR is "bst_add: Key does already exist",
     the first kept; CHAR that can't be opened ends dhtml with status
     1, after the HTML's head.
   - A bad option, or -t with nothing after it, is getopt's message and
     the usage, status 1. Operands are passed over: dhtml reads
     standard input.

   Where this differs (docs/user/differences.md):
   - \X'ULink <url>' makes <a href="<url>">: the C's rule for any line
     matched more and won, so the URL was dropped and only the </a>
     written (#1b).
   - The -t title, a link's target and an anchor's name have &, <, >
     and " written as entities; the C wrote them as they were (#2b).
   - A gap between lines is <p style="height: <n>px">, n its height in
     px at 96 an inch, from "x res"; the C wrote "heigh" and the
     height in troff's units, which browsers passed over (#3b).
   - At the end, a held ` or ' is put out and the size and font spans
     are closed, before </body> (#4b).
   - The wrong device's message has a space between its sentences
     (#6b).
   - </title> and </head> are on lines of their own (#5b).
   - After a change back to R or S the size's span is opened again;
     the C opened none, and the rest was set at 1em until the size
     changed (#8b). *)

IMPORT S := RoffStrings, RoffInput, RoffOut, RoffDiag, RoffArgs, RoffData,
  RoffReals, Getopt := RoffGetopt, UnixErrors;

CONST
  OptNames = "t:";
  (* the scanner's states, dhtml.l's start conditions *)
  Initial = 0; X = 1; FontNum = 2; FontNam = 3; T = 4; XX = 5;
  Link = 6; ULink = 7; Anchor = 8;
  DefaultRes = 2160;  (* devhtml's, if there is no "x res" *)

TYPE
  (* a CHAR entry or a font position, by name or number *)
  Entry = POINTER TO EntryDesc;
  EntryDesc = RECORD
    name: S.String;
    num: LONGINT;
    value: S.String;
    next: Entry
  END;

VAR
  title: S.String;  (* -t's, or NIL *)
  (* CHAR's entries: a single byte's, a number's, a name's *)
  chrdat: ARRAY 256 OF S.String;
  numdat, namdat: Entry;
  fonts: Entry;  (* the fonts by position, from "x font" *)
  fontsize: LONGINT;
  hdec: LONGINT;  (* the width of what was set since the last motion *)
  prevchar: CHAR;  (* a held ` or ', or 0X *)
  prevfont: S.String;
  fontOpen, sizeOpen: BOOLEAN;  (* the C's closefont and size_end *)
  lineheight, totalh, prevv: LONGINT;
  res: LONGINT;  (* troff's units an inch *)
  in: S.String; n: LONGINT;  (* the input, in[0 .. n-1] *)

(* "<name>: " and msg, a message *)
PROCEDURE Begin(msg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(msg)
END Begin;

PROCEDURE End;
BEGIN
  RoffDiag.Ln; RoffDiag.End
END End;

(* s with &, <, > and " as entities (#2b) *)
PROCEDURE Escaped(s-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    CASE s[i] OF
      "&": RoffOut.String("&amp;")
    | "<": RoffOut.String("&lt;")
    | ">": RoffOut.String("&gt;")
    | 22X: RoffOut.String("&quot;")
    ELSE RoffOut.Char(s[i])
    END;
    INC(i)
  END
END Escaped;

(* The entry of list with the name, or NIL *)
PROCEDURE ByName(list: Entry; name-: ARRAY OF CHAR): Entry;
BEGIN
  WHILE (list # NIL) & ~S.Equal(list.name^, name) DO list := list.next END;
  RETURN list
END ByName;

PROCEDURE ByNum(list: Entry; num: LONGINT): Entry;
BEGIN
  WHILE (list # NIL) & (list.num # num) DO list := list.next END;
  RETURN list
END ByNum;

PROCEDURE Add(VAR list: Entry; name: S.String; num: LONGINT; value: S.String);
  VAR e: Entry;
BEGIN
  NEW(e); e.name := name; e.num := num; e.value := value; e.next := list;
  list := e
END Add;

PROCEDURE Exists;
BEGIN
  RoffDiag.Start; RoffDiag.String("bst_add: Key does already exist"); End
END Exists;

(* b[start .. start+len-1] as a String: RoffStrings.Sub stops at b's
   first 0X, and ReadChar writes 0Xs into b as it goes *)
PROCEDURE Part(b-: ARRAY OF CHAR; start, len: LONGINT): S.String;
  VAR r: S.String; i: LONGINT;
BEGIN
  NEW(r, len + 1);
  FOR i := 0 TO len - 1 DO r[i] := b[start + i] END;
  r[len] := 0X;
  RETURN r
END Part;

(* CHAR, read: char_open, with lib.c's lineskip, get_word and get_line.
   A key is a word at the start of a line, after blanks; the rest of
   the line, after blanks and tabs, is its HTML. A word of one byte is
   that byte's; one of digits only, but not two, a number's; any other
   a name's. A line whose first word is "#", after blanks, is a
   comment; one with "#" at its very start is not. A word ends with
   the line has its newline overwritten, as get_word overwrites it, so
   its HTML is the next line, whole. *)
PROCEDURE ReadChar;
  VAR r: RoffInput.Reader; err, msg: UnixErrors.Error; path, b, w, l: S.String;
    p, len, ws, we, k, i: LONGINT; digits, others: BOOLEAN; c: CHAR;
    text: ARRAY UnixErrors.TextLen OF CHAR;

  PROCEDURE Blank(c: CHAR): BOOLEAN;
  BEGIN
    RETURN (c = 0X) OR (c = " ") OR (c = 9X) OR (c = 0AX)
  END Blank;

BEGIN
  path := S.Concat(RoffData.fontDir^, "/devhtml/CHAR");
  IF ~RoffInput.Open(path^, r, err) THEN
    (* perror(NULL)'s text alone *)
    UnixErrors.SetSystem(msg, err.code, "");
    i := 2;
    WHILE msg.text[i] # 0X DO text[i - 2] := msg.text[i]; INC(i) END;
    text[i - 2] := 0X;
    Begin("open("); RoffDiag.String(path^); RoffDiag.String(") failed: ");
    RoffDiag.String(text); End;
    RoffDiag.Exit(1)
  END;
  RoffInput.ReadAll(r, b, len); RoffInput.Close(r);
  p := 0;
  LOOP
    (* lineskip: blanks, and comments begun after a blank on their line *)
    LOOP
      k := 0;
      WHILE (p < len) & Blank(b[p]) DO
        IF b[p] = 0AX THEN k := 0 ELSE INC(k) END;
        INC(p)
      END;
      IF (p = len) OR (k = 0) OR (b[p] # "#") THEN EXIT END;
      WHILE (p < len) & (b[p] # 0X) & (b[p] # 0AX) DO INC(p) END
    END;
    IF p = len THEN EXIT END;
    (* get_word *)
    ws := p; digits := FALSE; others := FALSE;
    WHILE (p < len) & ~Blank(b[p]) DO
      IF (b[p] >= "0") & (b[p] <= "9") THEN digits := TRUE ELSE others := TRUE END;
      INC(p)
    END;
    we := p;
    IF p = len THEN EXIT END;
    b[p] := 0X;
    (* get_line *)
    WHILE (p < len) & ((b[p] = 0X) OR (b[p] = " ") OR (b[p] = 9X)) DO INC(p) END;
    IF p = len THEN EXIT END;
    k := p;
    WHILE (p < len) & (b[p] # 0X) & (b[p] # 0AX) DO INC(p) END;
    l := Part(b^, k, p - k);
    IF p < len THEN b[p] := 0X END;
    w := Part(b^, ws, we - ws);
    IF we - ws = 1 THEN
      c := w[0];
      IF chrdat[ORD(c)] # NIL THEN Exists ELSE chrdat[ORD(c)] := l END
    ELSIF (we - ws # 2) & ~others THEN
      k := S.Atoi(w^, 0);
      IF ByNum(numdat, k) # NIL THEN Exists ELSE Add(numdat, NIL, k, l) END
    ELSE
      IF ByName(namdat, w^) # NIL THEN Exists ELSE Add(namdat, w, 0, l) END
    END;
    IF p = len THEN EXIT END
  END
END ReadChar;

(* c, or its HTML from CHAR: chrout *)
PROCEDURE Chrout(c: CHAR);
BEGIN
  IF chrdat[ORD(c)] # NIL THEN RoffOut.String(chrdat[ORD(c)]^)
  ELSE RoffOut.Char(c)
  END
END Chrout;

(* Puts out a held ` or ': clslig *)
PROCEDURE Clslig;
BEGIN
  IF prevchar # 0X THEN Chrout(prevchar); prevchar := 0X END
END Clslig;

PROCEDURE Hdecr;
BEGIN
  INC(hdec, 10 * fontsize)
END Hdecr;

(* char_c *)
PROCEDURE CharC(c: CHAR);
BEGIN
  IF (c = "`") OR (c = "'") THEN
    IF prevchar = 0X THEN prevchar := c
    ELSIF c # prevchar THEN Chrout(prevchar); prevchar := c
    ELSE
      IF c = "`" THEN RoffOut.String("&ldquo;")
      ELSE RoffOut.String("&rdquo;")
      END;
      prevchar := 0X
    END
  ELSE
    Clslig; Chrout(c)
  END;
  Hdecr
END CharC;

(* char_N *)
PROCEDURE CharN(i: LONGINT);
  VAR e: Entry;
BEGIN
  Clslig;
  e := ByNum(numdat, i);
  IF e # NIL THEN RoffOut.String(e.value^)
  ELSE RoffOut.String("&#"); RoffOut.Int(i); RoffOut.Char(";")
  END;
  Hdecr
END CharN;

(* char_C *)
PROCEDURE CharName(s-: ARRAY OF CHAR);
  VAR e: Entry;
BEGIN
  Clslig;
  e := ByName(namdat, s);
  IF e # NIL THEN RoffOut.String(e.value^)
  ELSE
    Begin("Unknown character name "); RoffDiag.Char(22X);
    RoffDiag.String(s); RoffDiag.Char(22X); End
  END;
  Hdecr
END CharName;

PROCEDURE CloseSize;
BEGIN
  IF sizeOpen THEN RoffOut.String("</span>"); sizeOpen := FALSE END
END CloseSize;

(* out_s *)
PROCEDURE OutS(i: LONGINT);
  VAR g: ARRAY 64 OF CHAR;
BEGIN
  fontsize := i;
  Clslig; CloseSize;
  IF fontsize # 10 THEN
    RoffReals.G(fontsize / 10.0D0, g);
    RoffOut.String('<span style="font-size: '); RoffOut.String(g);
    RoffOut.String('em">');
    sizeOpen := TRUE
  END
END OutS;

PROCEDURE Span(style-: ARRAY OF CHAR);
BEGIN
  RoffOut.String('<span style="'); RoffOut.String(style);
  RoffOut.String('">');
  fontOpen := TRUE
END Span;

(* out_f *)
PROCEDURE OutF(num: LONGINT);
  VAR e: Entry; nam: S.String;
BEGIN
  Clslig;
  e := ByNum(fonts, num);
  IF e # NIL THEN nam := e.value
  ELSE
    nam := S.New("R");
    IF num # 1 THEN Begin("Unknown font "); RoffDiag.Int(num); End END
  END;
  IF S.Equal(nam^, prevfont^) THEN RETURN END;
  CloseSize;
  IF fontOpen THEN RoffOut.String("</span>"); fontOpen := FALSE END;
  prevfont := nam;
  (* R and S have no span of their own, but the size's is opened again
     below, as after any other font: the C returned here, and the rest
     was set at 1em until the size changed (#8b) *)
  IF S.Equal(nam^, "R") OR S.Equal(nam^, "S") THEN
  ELSIF S.Equal(nam^, "I") THEN Span("font-style: italic")
  ELSIF S.Equal(nam^, "B") THEN Span("font-weight: bold")
  ELSIF S.Equal(nam^, "BI") THEN Span("font-weight: bold; font-style: italic")
  ELSIF S.Equal(nam^, "CW") OR S.Equal(nam^, "CR") OR S.Equal(nam^, "C") THEN
    Span("font-family: monospace")
  ELSIF S.Equal(nam^, "CI") THEN Span("font-family: monospace; font-style: italic")
  ELSIF S.Equal(nam^, "CB") THEN Span("font-family: monospace; font-weight: bold")
  ELSIF S.Equal(nam^, "H") THEN Span("font-family: sans-serif")
  ELSIF S.Equal(nam^, "HI") THEN Span("font-family: sans-serif; font-style: italic")
  ELSIF S.Equal(nam^, "HB") THEN Span("font-family: sans-serif; font-weight: bold")
  ELSE
    Begin("Unknown font name "); RoffDiag.Char(22X); RoffDiag.String(nam^);
    RoffDiag.Char(22X); End
  END;
  OutS(fontsize)
END OutF;

(* out_n *)
PROCEDURE OutN(i: LONGINT);
BEGIN
  Clslig; lineheight := i
END OutN;

(* out_V: a new line, or an empty <p> as high as the space before it *)
PROCEDURE OutV(i: LONGINT);
  VAR d, px: LONGINT;
BEGIN
  Clslig;
  IF i < 0 THEN RETURN END;
  IF i < prevv THEN prevv := i; RETURN END;
  IF lineheight = 0 THEN RETURN END;
  INC(prevv, lineheight);
  d := i - prevv;
  IF d > 0 THEN
    (* in px, 96 an inch, rounded (#3b) *)
    px := (d * 96 + res DIV 2) DIV res;
    RoffOut.String('<p style="height: '); RoffOut.Int(px);
    RoffOut.String('px"></p>'); RoffOut.Ln;
    prevv := i
  ELSE
    RoffOut.String("<br>"); RoffOut.Ln
  END;
  lineheight := 0; totalh := 0; hdec := 0
END OutV;

(* out_h *)
PROCEDURE OutH(i: LONGINT);
  VAR g: ARRAY 64 OF CHAR;
BEGIN
  IF lineheight # 0 THEN DEC(i, totalh) ELSE INC(totalh, i) END;
  DEC(i, hdec); hdec := 0;
  IF i > 0 THEN
    RoffReals.G(i / 20.0D0, g);
    RoffOut.String('<span style="display: inline-block; width: ');
    RoffOut.String(g); RoffOut.String('pt"></span>')
  END
END OutH;

(* out_w *)
PROCEDURE OutW;
BEGIN
  Clslig; RoffOut.Char(" "); INC(hdec, 10 * fontsize)
END OutW;

(* out_x_f *)
PROCEDURE OutXF(num: LONGINT; nam: S.String);
  VAR e: Entry;
BEGIN
  e := ByNum(fonts, num);
  IF e = NIL THEN Add(fonts, NIL, num, nam) ELSE e.value := nam END
END OutXF;

(* out_x_T *)
PROCEDURE OutXT(dev-: ARRAY OF CHAR);
BEGIN
  IF ~S.Equal(dev, "html") THEN
    Begin("Invalid troff output device "); RoffDiag.Char(22X);
    RoffDiag.String(dev); RoffDiag.Char(22X);
    (* the C had no space after the full stop (#6b) *)
    RoffDiag.String('. Please use troff with option "-Thtml".'); End
  END
END OutXT;

(* The scanner's measures of the input from i: each the length of a
   run that a part of a rule matches *)
PROCEDURE Digits(i: LONGINT): LONGINT;
  VAR j: LONGINT;
BEGIN
  j := i;
  WHILE (j < n) & (in[j] >= "0") & (in[j] <= "9") DO INC(j) END;
  RETURN j - i
END Digits;

(* {NWS}: any byte but a blank or a newline *)
PROCEDURE NonBlanks(i: LONGINT): LONGINT;
  VAR j: LONGINT;
BEGIN
  j := i;
  WHILE (j < n) & (in[j] # " ") & (in[j] # 0AX) DO INC(j) END;
  RETURN j - i
END NonBlanks;

(* {WS}: blanks only, not tabs *)
PROCEDURE Blanks(i: LONGINT): LONGINT;
  VAR j: LONGINT;
BEGIN
  j := i;
  WHILE (j < n) & (in[j] = " ") DO INC(j) END;
  RETURN j - i
END Blanks;

(* ".*": up to the newline *)
PROCEDURE Rest(i: LONGINT): LONGINT;
  VAR j: LONGINT;
BEGIN
  j := i;
  WHILE (j < n) & (in[j] # 0AX) DO INC(j) END;
  RETURN j - i
END Rest;

(* Whether in[i ..] begins with s *)
PROCEDURE Begins(i: LONGINT; s-: ARRAY OF CHAR): BOOLEAN;
  VAR k: LONGINT;
BEGIN
  k := 0;
  WHILE (s[k] # 0X) & (i + k < n) & (in[i + k] = s[k]) DO INC(k) END;
  RETURN s[k] = 0X
END Begins;

(* The length of a number at i, an optional "-" and digits, or 0 *)
PROCEDURE Number(i: LONGINT): LONGINT;
  VAR k: LONGINT;
BEGIN
  k := 0;
  IF (i < n) & (in[i] = "-") THEN k := 1 END;
  IF Digits(i + k) = 0 THEN RETURN 0 END;
  RETURN k + Digits(i + k)
END Number;

(* atoi of in[i ..] *)
PROCEDURE Atoi(i, len: LONGINT): LONGINT;
  VAR s: S.String;
BEGIN
  s := S.Sub(in^, i, len);
  RETURN S.Atoi(s^, 0)
END Atoi;

(* "Ignore '<c>'", the rule for a byte nothing else matches *)
PROCEDURE Ignore(c: CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String("Ignore '"); RoffDiag.Char(c);
  RoffDiag.Char("'"); End
END Ignore;

(* "x res <n> ...": the units an inch, for the gaps' heights (#3b) *)
PROCEDURE Res(i: LONGINT);
  VAR k: LONGINT;
BEGIN
  IF Begins(i, "res ") THEN
    INC(i, 4 + Blanks(i + 4)); k := Digits(i);
    IF k > 0 THEN
      res := Atoi(i, k);
      IF res <= 0 THEN res := DefaultRes END
    END
  END
END Res;

(* The ditroff, read: dhtml.l's rules *)
PROCEDURE Scan;
  VAR pos, k, w, best, rule, i0: LONGINT; state: INTEGER; c: CHAR;
    s: S.String;

  (* the rule r, of length len, if it matches more than the best yet *)
  PROCEDURE Try(r, len: LONGINT);
  BEGIN
    IF len > best THEN best := len; rule := r END
  END Try;

  PROCEDURE Echo;
  BEGIN
    RoffOut.Char(in[pos]); INC(pos)
  END Echo;

BEGIN
  pos := 0; state := Initial; i0 := 0;
  WHILE pos < n DO
    c := in[pos];
    CASE state OF
      Initial:
      CASE c OF
        "c":
        IF (pos + 1 < n) & (in[pos + 1] # 0AX) THEN
          CharC(in[pos + 1]); INC(pos, 2)
        ELSE Ignore(c); INC(pos)
        END
      | "0" .. "9":
        IF (pos + 2 < n) & (Digits(pos + 1) > 0) & (in[pos + 2] # 0AX) THEN
          CharC(in[pos + 2]); INC(pos, 3)
        ELSE Ignore(c); INC(pos)
        END
      | "C":
        k := NonBlanks(pos + 1);
        IF k > 0 THEN
          s := S.Sub(in^, pos + 1, k); CharName(s^); INC(pos, 1 + k)
        ELSE Ignore(c); INC(pos)
        END
      | "w": OutW; INC(pos)
      | "H", "h", "V", "v":
        k := Number(pos + 1);
        IF k = 0 THEN Ignore(c); INC(pos)
        ELSE
          IF c = "h" THEN OutH(Atoi(pos + 1, k))
          ELSIF c = "V" THEN OutV(Atoi(pos + 1, k))
          ELSIF c = "v" THEN
            s := S.Sub(in^, pos + 1, k);
            RoffDiag.Start; RoffDiag.String("Ignore v "); RoffDiag.String(s^);
            End
          END;
          INC(pos, 1 + k)
        END
      | "f", "N", "s", "p":
        k := Digits(pos + 1);
        IF k = 0 THEN Ignore(c); INC(pos)
        ELSE
          IF c = "f" THEN OutF(Atoi(pos + 1, k))
          ELSIF c = "N" THEN CharN(Atoi(pos + 1, k))
          ELSIF c = "s" THEN OutS(Atoi(pos + 1, k))
          END;
          INC(pos, 1 + k)
        END
      | "n":
        k := Digits(pos + 1);
        IF k > 0 THEN w := Blanks(pos + 1 + k) ELSE w := 0 END;
        IF (w > 0) & (Digits(pos + 1 + k + w) > 0) THEN
          OutN(Atoi(pos + 1, k));
          INC(pos, 1 + k + w + Digits(pos + 1 + k + w))
        ELSE Ignore(c); INC(pos)
        END
      | "x":
        w := Blanks(pos + 1);
        IF w > 0 THEN state := X; INC(pos, 1 + w)
        ELSE Ignore(c); INC(pos)
        END
      | "D":
        k := Rest(pos + 1);
        IF k > 0 THEN INC(pos, 1 + k) ELSE Ignore(c); INC(pos) END
      | 0AX: INC(pos)
      ELSE Ignore(c); INC(pos)
      END
    | X:
      IF (c = "f") OR (c = "T") OR (c = "X") THEN
        k := NonBlanks(pos + 1); w := Blanks(pos + 1 + k);
        IF w = 0 THEN Echo
        ELSE
          IF c = "f" THEN state := FontNum
          ELSIF c = "T" THEN state := T
          ELSE state := XX
          END;
          INC(pos, 1 + k + w)
        END
      ELSE
        (* [^fTX].*: a newline too, and the next line with it *)
        IF c # 0AX THEN Res(pos) END;
        INC(pos, 1 + Rest(pos + 1)); state := Initial
      END
    | FontNum:
      k := Digits(pos);
      IF k > 0 THEN w := Blanks(pos + k) ELSE w := 0 END;
      IF w > 0 THEN i0 := Atoi(pos, k); state := FontNam; INC(pos, k + w)
      ELSE Echo
      END
    | FontNam, T:
      k := NonBlanks(pos);
      IF k = 0 THEN Echo
      ELSE
        s := S.Sub(in^, pos, k);
        IF state = FontNam THEN OutXF(i0, s) ELSE OutXT(s^) END;
        INC(pos, k); state := Initial
      END
    | XX:
      best := 0; rule := 0;
      IF Begins(pos, "Link") THEN
        w := Blanks(pos + 4);
        IF w > 0 THEN Try(1, 4 + w) END;
        IF (pos + 4 + w < n) & (in[pos + 4 + w] = 0AX) THEN Try(3, 5 + w) END
      END;
      IF Begins(pos, "ULink") THEN
        w := Blanks(pos + 5);
        IF w > 0 THEN Try(2, 5 + w) END;
        IF (pos + 5 + w < n) & (in[pos + 5 + w] = 0AX) THEN Try(3, 6 + w) END
      END;
      IF Begins(pos, "Anchor") THEN
        w := Blanks(pos + 6);
        IF w > 0 THEN Try(4, 6 + w) END
      END;
      IF Begins(pos, "LC_TYPE") THEN Try(5, 7 + Rest(pos + 7)) END;
      IF (c # "A") & (c # "L") THEN Try(6, 1 + Rest(pos + 1)) END;
      (* ULink and its URL: the C's catch-all, longer, took it (#1b) *)
      IF (rule = 6) & Begins(pos, "ULink") & (Blanks(pos + 5) > 0) THEN
        rule := 2; best := 5 + Blanks(pos + 5)
      END;
      CASE rule OF
        0: Echo
      | 1: state := Link; INC(pos, best)
      | 2: state := ULink; INC(pos, best)
      | 3: RoffOut.String("</a>"); state := Initial; INC(pos, best)
      | 4: state := Anchor; INC(pos, best)
      | 5, 6: state := Initial; INC(pos, best)
      END
    | Link, ULink, Anchor:
      k := Rest(pos);
      IF k = 0 THEN Echo
      ELSE
        s := S.Sub(in^, pos, k);
        IF state = Link THEN
          RoffOut.String('<a href="#'); Escaped(s^); RoffOut.String('">')
        ELSIF state = ULink THEN
          RoffOut.String('<a href="'); Escaped(s^); RoffOut.String('">')
        ELSE
          RoffOut.String('<span id="'); Escaped(s^);
          RoffOut.String('"></span>')
        END;
        INC(pos, k); state := Initial
      END
    END
  END
END Scan;

PROCEDURE Usage;
  VAR name: S.String;
BEGIN
  name := RoffArgs.Get(0);
  RoffDiag.Start; RoffDiag.String("Usage: "); RoffDiag.String(name^);
  RoffDiag.String(" [-t title] < ditroff_output > html_output"); End;
  RoffDiag.Exit(1)
END Usage;

PROCEDURE Options;
  VAR p: Getopt.Parser; ch: CHAR; arg: S.String;
BEGIN
  p := Getopt.New(OptNames);
  WHILE Getopt.Next(p, ch, arg) DO
    CASE ch OF
      "t": title := arg
    | "?": Usage
    END
  END
END Options;

PROCEDURE BeginHtml;
BEGIN
  RoffOut.String("<!DOCTYPE html>"); RoffOut.Ln;
  RoffOut.String('<html lang="en">'); RoffOut.Ln;
  RoffOut.String("  <head>"); RoffOut.Ln;
  RoffOut.String('    <meta charset="utf-8">'); RoffOut.Ln;
  RoffOut.String("    <title>");
  IF title # NIL THEN Escaped(title^) END;
  (* the C's printf had no newline here, so </head> followed on the
     same line (#5b) *)
  RoffOut.String("</title>"); RoffOut.Ln;
  RoffOut.String("  </head>"); RoffOut.Ln;
  RoffOut.String("  <body>"); RoffOut.Ln
END BeginHtml;

PROCEDURE EndHtml;
BEGIN
  (* the held character, and the spans left open (#4b) *)
  Clslig; CloseSize;
  IF fontOpen THEN RoffOut.String("</span>"); fontOpen := FALSE END;
  RoffOut.Ln;
  RoffOut.String("  </body>"); RoffOut.Ln;
  RoffOut.String("</html>"); RoffOut.Ln
END EndHtml;

VAR name: S.String; stdin: RoffInput.Reader; i: INTEGER;

BEGIN
  (* messages are named by the command as it was run, path and all *)
  name := RoffArgs.Get(0); RoffDiag.SetName(name^);
  title := NIL;
  FOR i := 0 TO 255 DO chrdat[i] := NIL END;
  numdat := NIL; namdat := NIL; fonts := NIL;
  fontsize := 0; hdec := 0; prevchar := 0X; prevfont := S.New("R");
  fontOpen := FALSE; sizeOpen := FALSE;
  lineheight := 0; totalh := 0; prevv := 0; res := DefaultRes;
  Options;
  BeginHtml;
  ReadChar;
  stdin := RoffInput.OpenStdin("-");
  RoffInput.ReadAll(stdin, in, n);
  Scan;
  EndHtml;
  RoffDiag.Exit(0)
END dhtml.
