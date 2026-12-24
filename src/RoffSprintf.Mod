MODULE RoffSprintf;
(* RoffSprintf: a format of doubles written as C's snprintf writes it
   into a buffer of a given size, for the sprintf of pic and grap and
   grap's formats of ticks and plotted numbers, whose C passes doubles
   to the user's format.

   New code, with no C original: BSD 3-Clause (LICENSE). Moved from
   PicObj in Phase 12.1, chunk 2.

   Its conversions of doubles ("%e", "%f", "%g" and their capitals),
   with their flags, width and precision, take the arguments in turn,
   0 past those given (where the C read past its arguments); "%%" is
   "%". Any other conversion, which the C passed a double where it
   wanted another type, is copied as it is written, and the first is
   warned of, as gpic does (the user's #6b of 2026-12-13 for pic, #4b
   of 2026-12-14 for grap); a "%" at the end is copied too, unwarned,
   as gpic does. *)

IMPORT RoffReals, RoffStrings;

CONST
  Max* = 999;  (* the most bytes a buffer holds, less its NUL *)

TYPE
  Str = RoffStrings.String;
  Warner* = PROCEDURE (s-: ARRAY OF CHAR);

(* fmt formatted with args[0..nargs-1], its first max bytes kept;
   warn is told of the first conversion that isn't made *)
PROCEDURE Format*(fmt-: ARRAY OF CHAR; args-: ARRAY OF LONGREAL;
    nargs, max: INTEGER; warn: Warner): Str;
VAR buf: ARRAY Max + 1 OF CHAR; n, i, j, width, prec, arg, pad: INTEGER;
  minus, plus, space, alt, zero, warned: BOOLEAN; conv: CHAR; x: LONGREAL;
  msg: ARRAY 64 OF CHAR;
  body: ARRAY 2 * RoffReals.MaxPrec + 400 OF CHAR; sign: ARRAY 2 OF CHAR;

  PROCEDURE Put(c: CHAR);
  BEGIN
    IF n < max THEN buf[n] := c; INC(n) END
  END Put;

  (* digits at fmt[j], as a number, j left after them *)
  PROCEDURE Number(): INTEGER;
  VAR v: INTEGER;
  BEGIN
    v := 0;
    WHILE (fmt[j] >= "0") & (fmt[j] <= "9") DO
      IF v < 100000 THEN v := v * 10 + ORD(fmt[j]) - ORD("0") END;
      INC(j)
    END;
    RETURN v
  END Number;

BEGIN
  ASSERT(max <= Max);
  n := 0; i := 0; arg := 0; warned := FALSE;
  WHILE fmt[i] # 0X DO
    IF fmt[i] # "%" THEN Put(fmt[i]); INC(i)
    ELSE
      j := i + 1;
      minus := FALSE; plus := FALSE; space := FALSE; alt := FALSE; zero := FALSE;
      LOOP
        CASE fmt[j] OF
        | "-": minus := TRUE
        | "+": plus := TRUE
        | " ": space := TRUE
        | "#": alt := TRUE
        | "0": zero := TRUE
        | "'":
        ELSE EXIT
        END;
        INC(j)
      END;
      width := Number();
      prec := -1;
      IF fmt[j] = "." THEN INC(j); prec := Number() END;
      WHILE (fmt[j] = "l") OR (fmt[j] = "L") DO INC(j) END;
      conv := fmt[j];
      IF conv = "%" THEN Put("%"); i := j + 1
      ELSIF (CAP(conv) = "E") OR (CAP(conv) = "F") OR (CAP(conv) = "G") THEN
        IF arg < nargs THEN x := args[arg] ELSE x := 0 END;
        INC(arg);
        RoffReals.Format(x, CHR(ORD(CAP(conv)) - ORD("A") + ORD("a")), prec, alt, body);
        IF (conv >= "A") & (conv <= "Z") THEN
          FOR j := 0 TO SHORT(RoffStrings.Length(body)) - 1 DO body[j] := CAP(body[j]) END
        END;
        sign := "";
        IF body[0] = "-" THEN
          sign := "-"; j := 1
        ELSE
          j := 0;
          IF plus THEN sign := "+" ELSIF space THEN sign := " " END
        END;
        pad := width - SHORT(RoffStrings.Length(sign) + RoffStrings.Length(body) - j);
        (* "0" pads after the sign, but not an infinity or a NaN *)
        IF zero & ~minus & (body[j] >= "0") & (body[j] <= "9") THEN
          IF sign[0] # 0X THEN Put(sign[0]) END;
          WHILE pad > 0 DO Put("0"); DEC(pad) END
        ELSE
          IF ~minus THEN WHILE pad > 0 DO Put(" "); DEC(pad) END END;
          IF sign[0] # 0X THEN Put(sign[0]) END
        END;
        WHILE body[j] # 0X DO Put(body[j]); INC(j) END;
        WHILE pad > 0 DO Put(" "); DEC(pad) END;
        i := i + 1;
        (* past the conversion *)
        WHILE fmt[i] # conv DO INC(i) END;
        INC(i)
      ELSE
        (* copied as written, to its conversion *)
        IF (conv # 0X) & ~warned THEN
          msg := "invalid sprintf conversion specifier '?'";
          msg[RoffStrings.Length(msg) - 2] := conv;
          warn(msg); warned := TRUE
        END;
        IF conv # 0X THEN INC(j) END;
        WHILE i < j DO Put(fmt[i]); INC(i) END
      END
    END
  END;
  buf[n] := 0X;
  RETURN RoffStrings.New(buf)
END Format;

END RoffSprintf.
