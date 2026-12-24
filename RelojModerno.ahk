;@Ahk2Exe-SetDescription Reloj Moderno
;@Ahk2Exe-SetProductName Reloj Moderno
;@Ahk2Exe-SetCompanyName EsqueletonBX
;@Ahk2Exe-SetCopyright © 2026 EsqueletonBX
;@Ahk2Exe-SetFileVersion 1.0.0
;@Ahk2Exe-SetProductVersion 1.0.0
;@Ahk2Exe-SetOrigFilename RelojModerno.exe

#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#DllLoad gdiplus
#DllLoad dwmapi
; ══════════════════════════════════════════════════════════════════
;  RELOJ MODERNO  ·  AutoHotkey v2.0.35
;  Alarmas, temporizador, cronómetro, reloj mundial y enfoque. Un solo archivo, sin librerías externas.
;  Queda junto a la hora de Windows para que las alarmas suenen aunque cierres la ventana.
;  Temas: Mica · Mica Alt · Acrílico · Sólido · HyperGlass
;
;  Índice:  Gfx (dibujo) · Tema (colores y materiales) · Papel (vidrio) · Ed (campos) ·
;           Actualiza · Rueda · App
; ══════════════════════════════════════════════════════════════════
KeyHistory(0)
ListLines(0)
Persistent()
App.Start()
Critical("Off")

; ══════════════════════════ DIBUJO (GDI+) ═════════════════════════════
class Gfx {
    static hdc := 0, hbm := 0, viejo := 0, bmp := 0, g := 0, esc := 1
    static pinceles := Map(), lapices := Map(), fuentes := Map(), formatos := Map()
    static fam := Map(), iconos := Map(), letra := "Nítido"
    static x1 := -1e9, y1 := -1e9, x2 := 1e9, y2 := 1e9     ; zona que se está redibujando
    static Fuera(x, y, w, h) => x > this.x2 || y > this.y2 || x + w < this.x1 || y + h < this.y1
    static Zona(z := 0) {
        this.x1 := z ? z[1] : -1e9, this.y1 := z ? z[2] : -1e9, this.x2 := z ? z[1] + z[3] : 1e9, this.y2 := z ? z[2] + z[4] : 1e9
    }

    static Init() {
        si := Buffer(24, 0), NumPut("uint", 1, si)
        DllCall("gdiplus\GdiplusStartup", "ptr*", &t := 0, "ptr", si, "ptr", 0)
        this.fam["n"] := this.Familia(["Segoe UI", "Tahoma", "Arial"], &h)
        this.fam["s"] := this.Familia(["Segoe UI Semibold"], &h)
        this.fam["l"] := this.Familia(["Segoe UI", "Tahoma", "Arial"], &h2)
        this.fam["m"] := this.Familia(["Cascadia Mono", "Consolas", "DejaVu Sans Mono", "Courier New"], &h2)
        this.negrita := !this.fam["s"]
        if this.negrita
            this.fam["s"] := this.fam["n"]
        SetTimer(ObjBindMethod(this, "Recorta"), -6000)    ; ya arrancó: lo que usó para abrirse se lo devuelve a Windows
    }
    ; Devuelve a Windows la memoria que el programa ya no está usando (la de arrancar, la de una pantalla que
    ; se cerró). No pierde nada: si vuelve a necesitar algo, Windows se lo da al instante
    static Recorta(*) => DllCall("psapi\EmptyWorkingSet", "ptr", -1)
    static Familia(lista, &hay) {
        for n in lista
            if !DllCall("gdiplus\GdipCreateFontFamilyFromName", "wstr", n, "ptr", 0, "ptr*", &f := 0) && f {
                hay := true
                return f
            }
        hay := false
        if (lista.Length > 2)
            DllCall("gdiplus\GdipGetGenericFontFamilySansSerif", "ptr*", &f := 0)
        return lista.Length > 2 ? f : 0
    }
    static Lienzo(pw, ph) {
        if this.g {
            DllCall("gdiplus\GdipDeleteGraphics", "ptr", this.g), DllCall("gdiplus\GdipDisposeImage", "ptr", this.bmp)
            DllCall("SelectObject", "ptr", this.hdc, "ptr", this.viejo), DllCall("DeleteObject", "ptr", this.hbm)
            DllCall("DeleteDC", "ptr", this.hdc)
        }
        bi := Buffer(40, 0)
        NumPut("uint", 40, "int", pw, "int", -ph, "ushort", 1, "ushort", 32, bi)
        this.hdc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
        this.hbm := DllCall("CreateDIBSection", "ptr", this.hdc, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
        this.viejo := DllCall("SelectObject", "ptr", this.hdc, "ptr", this.hbm, "ptr")
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", pw, "int", ph, "int", pw * 4, "int", 0xE200B, "ptr", bits, "ptr*", &b := 0)
        this.bmp := b, this.w := pw, this.h := ph
        this.Contexto(b)
    }
    static Contexto(b) {
        DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", b, "ptr*", &g := 0)
        DllCall("gdiplus\GdipSetSmoothingMode", "ptr", g, "int", 4)
        DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)
        DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", g, "int", this.Suavizado())
        DllCall("gdiplus\GdipScaleWorldTransform", "ptr", g, "float", this.esc, "float", this.esc, "int", 0)
        this.g := g
    }
    ; ¿el botón principal del mouse está apretado ahora mismo? Pregunta al mouse directamente:
    ; GetKeyState contesta según el último aviso leído, y si el de «soltó» se perdió, sigue diciendo que sí
    static BotonAbajo() => DllCall("GetAsyncKeyState", "int", DllCall("GetSystemMetrics", "int", 23) ? 2 : 1, "short") < 0
    static Seccion(pw, ph, &hb, &bits) {                    ; superficie de 32 bits con su propio DC
        bi := Buffer(40, 0), NumPut("uint", 40, "int", pw, "int", -ph, "ushort", 1, "ushort", 32, bi)
        dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
        hb := DllCall("CreateDIBSection", "ptr", dc, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
        DllCall("SelectObject", "ptr", dc, "ptr", hb)
        return dc
    }
    ; copia directa de una zona entre el lienzo y otra superficie (guarda = del lienzo hacia afuera)
    static Trae(dc, z, guarda := false) {
        DllCall("gdiplus\GdipFlush", "ptr", this.g, "int", 1), k := this.esc
        x := Max(0, Floor(z[1] * k)), y := Max(0, Floor(z[2] * k)), w := Min(this.w, Ceil((z[1] + z[3]) * k)) - x, h := Min(this.h, Ceil((z[2] + z[4]) * k)) - y
        DllCall("BitBlt", "ptr", guarda ? dc : this.hdc, "int", x, "int", y, "int", w, "int", h, "ptr", guarda ? this.hdc : dc, "int", x, "int", y, "uint", 0xCC0020)
        DllCall("GdiFlush")
    }
    ; 5: ClearType, el más nítido, solo sobre fondo opaco · 3: ajustado a los píxeles · 4: suave
    static Suavizado() => this.letra = "Suave" ? 4 : Tema.opaco ? 5 : 3
    static Limpia(c) => DllCall("gdiplus\GdipGraphicsClear", "ptr", this.g, "uint", c)
    static Pincel(c) {
        if this.pinceles.Has(c)
            return this.pinceles[c]
        if (this.pinceles.Count > 400) {
            for , p in this.pinceles
                DllCall("gdiplus\GdipDeleteBrush", "ptr", p)
            this.pinceles.Clear()
        }
        DllCall("gdiplus\GdipCreateSolidFill", "uint", c, "ptr*", &p := 0)
        return this.pinceles[c] := p
    }
    static Lapiz(c, t) {
        k := c "|" t
        if this.lapices.Has(k)
            return this.lapices[k]
        if (this.lapices.Count > 400) {
            for , p in this.lapices
                DllCall("gdiplus\GdipDeletePen", "ptr", p)
            this.lapices.Clear()
        }
        DllCall("gdiplus\GdipCreatePen1", "uint", c, "float", t, "int", 2, "ptr*", &p := 0)
        DllCall("gdiplus\GdipSetPenLineCap197819", "ptr", p, "int", 2, "int", 2, "int", 0)
        DllCall("gdiplus\GdipSetPenLineJoin", "ptr", p, "int", 2)
        return this.lapices[k] := p
    }
    static Camino(x, y, w, h, r) {
        DllCall("gdiplus\GdipCreatePath", "int", 0, "ptr*", &p := 0)
        if (Tema.redondo && r >= 4 && r <= 7)               ; controles más redondos; el borde de la ventana (8, o 7,4 con el grosor) queda
            r *= 1.75                                       ; igual, para que coincida con la esquina que pone Windows
        r := Min(r, w / 2, h / 2)
        if (r <= 0)
            DllCall("gdiplus\GdipAddPathRectangle", "ptr", p, "float", x, "float", y, "float", w, "float", h)
        else {
            d := r * 2
            for q in [[x, y, 180], [x + w - d, y, 270], [x + w - d, y + h - d, 0], [x, y + h - d, 90]]
                DllCall("gdiplus\GdipAddPathArc", "ptr", p, "float", q[1], "float", q[2], "float", d, "float", d, "float", q[3], "float", 90)
            DllCall("gdiplus\GdipClosePathFigure", "ptr", p)
        }
        return p
    }
    static Caja(x, y, w, h, r, c) {
        if (w <= 0 || h <= 0 || !(c >> 24) || this.Fuera(x, y, w, h))
            return
        p := this.Camino(x, y, w, h, r)
        DllCall("gdiplus\GdipFillPath", "ptr", this.g, "ptr", this.Pincel(c), "ptr", p)
        DllCall("gdiplus\GdipDeletePath", "ptr", p)
    }
    static Borde(x, y, w, h, r, c, t := 1) {
        if this.Fuera(x, y, w, h)
            return
        p := this.Camino(x + t / 2, y + t / 2, w - t, h - t, r - t / 2)
        if (Tema.redondo && c = Tema.P.borde && h > 8) {    ; borde de vidrio: más claro arriba, casi nada abajo
            d := Tema.P.oscuro
            DllCall("gdiplus\GdipCreateLineBrushFromRect", "ptr", this.RectF(x, y - 1, w, h + 2), "uint", d ? 0x4CFFFFFF : 0xE6FFFFFF, "uint", d ? 0x0CFFFFFF : 0x26FFFFFF, "int", 1, "int", 0, "ptr*", &b := 0)
            DllCall("gdiplus\GdipCreatePen2", "ptr", b, "float", t, "int", 2, "ptr*", &pn := 0)
            DllCall("gdiplus\GdipDrawPath", "ptr", this.g, "ptr", pn, "ptr", p)
            DllCall("gdiplus\GdipDeletePen", "ptr", pn), DllCall("gdiplus\GdipDeleteBrush", "ptr", b)
        } else
            DllCall("gdiplus\GdipDrawPath", "ptr", this.g, "ptr", this.Lapiz(c, t), "ptr", p)
        DllCall("gdiplus\GdipDeletePath", "ptr", p)
    }
    ; degradado lineal vertical (vert) u horizontal
    static Degrade(x, y, w, h, r, c1, c2, modo := 1) {
        rc := this.RectF(x - 1, y - 1, w + 2, h + 2)
        DllCall("gdiplus\GdipCreateLineBrushFromRect", "ptr", rc, "uint", c1, "uint", c2, "int", modo, "int", 0, "ptr*", &b := 0)
        p := this.Camino(x, y, w, h, r)
        DllCall("gdiplus\GdipFillPath", "ptr", this.g, "ptr", b, "ptr", p)
        DllCall("gdiplus\GdipDeletePath", "ptr", p), DllCall("gdiplus\GdipDeleteBrush", "ptr", b)
    }
    static RectF(x, y, w, h) {
        b := Buffer(16), NumPut("float", x, "float", y, "float", w, "float", h, b)
        return b
    }
    static Linea(x1, y1, x2, y2, c, t := 1) => DllCall("gdiplus\GdipDrawLine", "ptr", this.g, "ptr", this.Lapiz(c, t)
        , "float", x1, "float", y1, "float", x2, "float", y2)
    static Curva(pts, c, t) {                       ; pts: [x1, y1, x2, y2, ...]
        n := pts.Length // 2
        if (n < 2)
            return
        b := Buffer(n * 8)
        for v in pts
            NumPut("float", v, b, (A_Index - 1) * 4)
        DllCall("gdiplus\GdipDrawLines", "ptr", this.g, "ptr", this.Lapiz(c, t), "ptr", b, "int", n)
    }
    static Punto(cx, cy, r, c) => DllCall("gdiplus\GdipFillEllipse", "ptr", this.g, "ptr", this.Pincel(c)
        , "float", cx - r, "float", cy - r, "float", r * 2, "float", r * 2)
    static Aro(cx, cy, r, c, t) => DllCall("gdiplus\GdipDrawEllipse", "ptr", this.g, "ptr", this.Lapiz(c, t)
        , "float", cx - r, "float", cy - r, "float", r * 2, "float", r * 2)
    ; lo que cae fuera del recorte ni se intenta dibujar
    static Recorte(x, y, w, h) => (this.x1 := x, this.y1 := y, this.x2 := x + w, this.y2 := y + h, DllCall("gdiplus\GdipSetClipRect", "ptr", this.g, "float", x, "float", y, "float", w, "float", h, "int", 0))
    static SinRecorte() => (this.Zona(), DllCall("gdiplus\GdipResetClip", "ptr", this.g))

    static Fuente(tam, f) {
        k := tam "|" f
        if this.fuentes.Has(k)
            return this.fuentes[k]
        DllCall("gdiplus\GdipCreateFont", "ptr", this.fam[f], "float", tam, "int", f = "s" && this.negrita ? 1 : 0, "int", 2, "ptr*", &h := 0)
        return this.fuentes[k] := h
    }
    static Formato(al, corta) {
        k := al * 2 + corta
        if this.formatos.Has(k)
            return this.formatos[k]
        DllCall("gdiplus\GdipStringFormatGetGenericTypographic", "ptr*", &g := 0)
        DllCall("gdiplus\GdipCloneStringFormat", "ptr", g, "ptr*", &f := 0)
        DllCall("gdiplus\GdipSetStringFormatFlags", "ptr", f, "int", 0x5804)
        DllCall("gdiplus\GdipSetStringFormatAlign", "ptr", f, "int", al)
        DllCall("gdiplus\GdipSetStringFormatLineAlign", "ptr", f, "int", 1)
        DllCall("gdiplus\GdipSetStringFormatTrimming", "ptr", f, "int", corta ? 3 : 0)
        return this.formatos[k] := f
    }
    ; al: 0 izquierda, 1 centro, 2 derecha.  f: n normal, s seminegrita, l grande, m monoespaciada
    static Texto(t, x, y, w, h, tam, c, al := 0, f := "n", corta := false) => this.TextoC(Tr(t), x, y, w, h, tam, c, al, f, corta)
    static TextoC(t, x, y, w, h, tam, c, al := 0, f := "n", corta := false) {
        if (t = "" || this.Fuera(x, y, w, h))
            return
        DllCall("gdiplus\GdipDrawString", "ptr", this.g, "wstr", t, "int", -1, "ptr", this.Fuente(tam, f)
            , "ptr", this.RectF(x, y, w, h), "ptr", this.Formato(al, corta), "ptr", this.Pincel(c))
    }
    static Mide(t, tam, f := "n") => this.MideC(Tr(t), tam, f)
    static MideC(t, tam, f := "n") {
        if (t = "")
            return 0
        r := Buffer(16, 0)
        DllCall("gdiplus\GdipMeasureString", "ptr", this.g, "wstr", t, "int", -1, "ptr", this.Fuente(tam, f)
            , "ptr", this.RectF(0, 0, 0, 0), "ptr", this.Formato(0, false), "ptr", r, "ptr", 0, "ptr", 0)
        return NumGet(r, 8, "float")
    }

    ; ── Iconos de línea en una grilla de 24×24 ─────────────────────────
    ; P polilínea · C círculo · D punto · R rectángulo redondeado · A arco
    static dib := Map(
        "ajus", "P 3 7 13 7|P 19 7 21 7|C 16 7 2.6|P 3 17 5 17|P 11 17 21 17|C 8 17 2.6",
        "min", "P 5 12 19 12",
        "maxi", "R 5 5 14 14 2",
        "rest", "R 4 8 12 12 2|P 9 4.5 17.5 4.5 19.5 6.5 19.5 15",
        "cerrar", "P 6 6 18 18|P 18 6 6 18",
        "ok", "P 4 12.5 9.5 18 20 6.5",
        "abajo", "P 7 9.5 12 14.5 17 9.5",
        "combo", "P 8 9 12 5 16 9|P 8 15 12 19 16 15",
        "lupa", "C 10.5 10.5 6.5|P 15.5 15.5 21 21",
        "reloj", "C 12 12 9|P 12 7 12 12 15.5 14",
        "alarma", "C 12 13 7.5|P 12 9 12 13 14.8 14.8|P 3.8 6.2 7 3.4|P 20.2 6.2 17 3.4|P 7.2 19 5.6 21|P 16.8 19 18.4 21",
        "arena", "P 6 3 18 3|P 6 21 18 21|P 7.5 3 7.5 6.5 12 12 16.5 6.5 16.5 3|P 7.5 21 7.5 17.5 12 12 16.5 17.5 16.5 21",
        "crono", "C 12 13.5 7.5|P 12 13.5 12 9.8|P 9.5 2.8 14.5 2.8|P 12 2.8 12 6|P 18.2 6.8 19.8 5.2",
        "mundo", "C 12 12 9|P 3 12 21 12|P 12 3 9.2 7.5 8.4 12 9.2 16.5 12 21|P 12 3 14.8 7.5 15.6 12 14.8 16.5 12 21",
        "foco", "C 12 12 9|C 12 12 5|D 12 12 1.7",
        "play", "P 8 5 19 12 8 19 8 5",
        "pausa", "P 8.5 5.5 8.5 18.5|P 15.5 5.5 15.5 18.5",
        "reini", "P 4.00 12.50 4.46 15.17 5.78 17.53 7.82 19.32 10.34 20.33 13.04 20.43 15.63 19.63 17.80 18.01 19.31 15.75 19.98 13.13 19.73 10.43 18.59 7.97 16.70 6.03 14.27 4.83 11.58 4.51 8.94 5.11 6.65 6.55|P 4.2 3.4 5.4 7.9 9.8 6.9",
        "bandera", "P 6 21 6 3.5|P 6 4.2 17.5 4.2 15 8.2 17.5 12.2 6 12.2",
        "flota", "R 3 5 18 14 2.5|R 11.5 11.5 7 5 1.2",
        "sol", "C 12 12 4|P 12 2.5 12 5|P 12 19 12 21.5|P 2.5 12 5 12|P 19 12 21.5 12|P 5.3 5.3 7 7|P 17 17 18.7 18.7|P 5.3 18.7 7 17|P 17 7 18.7 5.3",
        "luna", "P 17.46 5.49 15.42 4.22 13.11 3.57 10.71 3.60 8.41 4.30 6.40 5.61 4.83 7.43 3.84 9.62 3.50 12.00 3.84 14.38 4.83 16.57 6.40 18.39 8.41 19.70 10.71 20.40 13.11 20.43 15.42 19.78 17.46 18.51 17.46 18.51 15.86 17.34 14.63 15.79 13.86 13.96 13.59 12.00 13.86 10.04 14.63 8.21 15.86 6.66 17.46 5.49",
        "saltar", "P 6 5.5 15 12 6 18.5 6 5.5|P 18 5.5 18 18.5",
        "arriba", "P 7 14.5 12 9.5 17 14.5",
        "campana", "P 6 17 6 11 6.00 11.00 6.46 8.70 7.76 6.76 9.70 5.46 12.00 5.00 14.30 5.46 16.24 6.76 17.54 8.70 18.00 11.00 18 17|P 4.5 17 19.5 17|P 10.5 20 13.5 20",
        "mas", "P 12 5 12 19|P 5 12 19 12",
        "lapiz", "P 4 20 5 15.5 16 4.5 19.5 8 8.5 19 4 20|P 13.8 6.8 17.2 10.2",
        "borrar", "P 4 6.5 20 6.5|P 9 6.5 9.5 3.8 14.5 3.8 15 6.5|P 6 6.5 7 20.5 17 20.5 18 6.5|P 10 10.5 10.3 16.8|P 14 10.5 13.7 16.8",
        "aviso", "C 12 12 9|P 12 7.5 12 13|D 12 16.3 1.1",
        "pantalla", "R 2.5 4 19 12.5 2|P 8.5 20 15.5 20|P 12 16.5 12 20",
        "tenue", "P 17.46 5.49 15.42 4.22 13.11 3.57 10.71 3.60 8.41 4.30 6.40 5.61 4.83 7.43 3.84 9.62 3.50 12.00 3.84 14.38 4.83 16.57 6.40 18.39 8.41 19.70 10.71 20.40 13.11 20.43 15.42 19.78 17.46 18.51 17.46 18.51 15.86 17.34 14.63 15.79 13.86 13.96 13.59 12.00 13.86 10.04 14.63 8.21 15.86 6.66 17.46 5.49",
        "teclado", "R 2.5 6 19 12 2.5|P 6.5 10 7.5 10|P 10.5 10 11.5 10|P 14.5 10 15.5 10|P 8 14 16 14")
    static Icono(n, x, y, tam, c, t := 1.6) {
        if this.Fuera(x, y, tam, tam)
            return
        if !this.iconos.Has(n) {
            r := []
            loop parse this.dib[n], "|"
                r.Push(StrSplit(A_LoopField, " "))
            this.iconos[n] := r
        }
        k := tam / 24
        for q in this.iconos[n]
            switch q[1] {
                case "P":
                    pts := []
                    loop q.Length - 1
                        pts.Push((A_Index & 1 ? x : y) + q[A_Index + 1] * k)
                    this.Curva(pts, c, t)
                case "C": this.Aro(x + q[2] * k, y + q[3] * k, q[4] * k, c, t)
                case "D": this.Punto(x + q[2] * k, y + q[3] * k, q[4] * k, c)
                case "R":
                    p := this.Camino(x + q[2] * k, y + q[3] * k, q[4] * k, q[5] * k, q[6] * k)
                    DllCall("gdiplus\GdipDrawPath", "ptr", this.g, "ptr", this.Lapiz(c, t), "ptr", p)
                    DllCall("gdiplus\GdipDeletePath", "ptr", p)
            }
    }
}

; ══════════════════════════ TEMA Y MATERIALES ═════════════════════════
class Tema {
    static materiales := ["Mica", "Mica Alt", "Acrílico", "Sólido", "HyperGlass"]
    static material := "Acrílico", modo := "Sistema", acento := "Sistema"
    static colores := Map("Celeste", [0x60CDFF, 0x005FB8], "Menta", [0x6CD9B0, 0x0B7A55], "Violeta", [0xC4A7FF, 0x6B3FC4]
        , "Rosa", [0xFF9CC8, 0xB8306F], "Naranja", [0xFFB26B, 0xB0530A], "Rojo", [0xFF99A4, 0xC42B1C], "Amarillo", [0xF9D65C, 0x7A5C00])
    static ordenCol := ["Sistema", "Celeste", "Menta", "Violeta", "Rosa", "Naranja", "Rojo", "Amarillo"]
    static P := {}, opaco := false, falso := false, motor := "Automático", falla := false, intens := "Normal", plano := false, tono := "Predeterminado", tonos := ["Predeterminado", "Grafito"]
    ; HyperGlass: los mismos ajustes que rustyfiles, de 0 a 100
    static vivo := true, escarcha := 52, tinte := 50, refraccion := 67, saturacion := 62, capa := 50, refMax := true, congela := true, vidrioWin := true, redondo := false
    ; los mismos valores de fábrica que rustyfiles
    static vidrioD := Map("escarcha", 52, "tinte", 50, "refraccion", 67, "saturacion", 62, "capa", 50), vidrioL := Map("vivo", 1, "refMax", 1, "congela", 1, "vidrioWin", 1)
    static LeeVidrio(L) {                                   ; L: (clave, valor si no está) => valor guardado
        for k, d in this.vidrioD
            try this.%k% := Max(0, Min(100, Integer(L(k, d))))
        for k, d in this.vidrioL
            this.%k% := L(k, d) = 1
    }
    static GuardaVidrio(d) {                                ; agrega al mapa de config lo del vidrio
        for k in this.vidrioD
            d[k] := this.%k%
        for k in this.vidrioL
            d[k] := this.%k% ? 1 : 0
    }

    static Col(rgb, a) => (Round(a * 255) << 24) | rgb
    static Mezcla(c1, c2, t) {
        r := 0
        for sh in [24, 16, 8, 0]
            a := c1 >> sh & 255, b := c2 >> sh & 255, r |= Round(a + (b - a) * t) << sh
        return r
    }
    static EsOscuro() {
        if (this.modo != "Sistema")
            return this.modo = "Oscuro"
        return !RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 0)
    }
    static Acentos() {
        if (this.acento != "Sistema")
            return this.colores[this.acento]
        try {
            h := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent", "AccentPalette")
            if (StrLen(h) >= 40)
                return [Integer("0x" SubStr(h, 9, 6)), Integer("0x" SubStr(h, 33, 6))]
        }
        return this.colores["Celeste"]
    }
    static Arma() {
        d := this.EsOscuro(), ac := this.Acentos()[d ? 1 : 2]
        C := ObjBindMethod(this, "Col"), t := d ? 0xFFFFFF : 0
        vidrio := this.material = "HyperGlass"
        this.redondo := vidrio && !this.plano               ; HyperGlass: controles más redondos y con borde de vidrio
        lum := (0.299 * (ac >> 16 & 255) + 0.587 * (ac >> 8 & 255) + 0.114 * (ac & 255))
        it := this.intens = "Más transparente" ? 0.55 : this.intens = "Más opaco" ? 1.6 : 1
        cp := this.capa / 100
        ; tonos lisos oscuros: ventana, panel y menús. Los mismos que usa rustyfiles cuando Windows no muestra la transparencia
        liso := this.tono = "Grafito" ? [0xFF202226, 0xFF1A1C1F, 0xFF2A2C2F] : this.plano && this.material = "Acrílico" ? [0xFF2D2D2D, 0xFF222222, 0xFF2F2F2F] : [0xFF202020, 0xFF1B1B1B, 0xFF2C2C2C]
        this.P := {
            oscuro: d,
            fondo: this.plano ? (d ? liso[1] : 0xFFEEF1F5) : C(d ? (this.tono = "Grafito" ? 0x202226 : 0x202020) : 0xF3F3F3, Min(0.95, it * (vidrio ? (this.win ? this.tinte / 100 * 0.4 : (d ? 0.32 : 0.44) * this.capa / 100) : d ? 0.40 : 0.30))),
            panel: this.plano ? (d ? liso[2] : 0xFFFAFBFD) : C(d ? 0x141414 : 0xFFFFFF, Min(0.95, it * (vidrio ? 0.80 * this.capa / 100 : d ? 0.45 : 0.50))),
            hoja: d ? liso[2] : 0xFFFBFCFD,
            tarjeta: d ? liso[3] : 0xFFF9F9F9,
            borde: C(t, d ? 0.08 : 0.09), divisor: C(t, 0.07),
            texto: C(t, d ? 0.97 : 0.92), texto2: C(t, d ? 0.82 : 0.70), texto3: C(t, d ? 0.60 : 0.55),
            sobre: C(t, d ? 0.07 : 0.045), aprieta: C(t, d ? 0.12 : 0.08), sel: C(t, d ? 0.09 : 0.065),
            ; HyperGlass: la capa de superficie decide cuánto tapan el vidrio las tarjetas, los botones y los campos
            num: vidrio && !this.plano ? (d ? C(0x3C3C3C, 0.08 + cp * 0.72) : C(0xFFFFFF, 0.25 + cp * 0.65)) : d ? C(0xFFFFFF, 0.085) : C(0xFFFFFF, 0.78),
            fun: vidrio && !this.plano ? (d ? C(0x2C2C2C, cp * 0.75) : C(0xFFFFFF, 0.10 + cp * 0.70)) : d ? C(0xFFFFFF, 0.042) : C(0xFFFFFF, 0.40),
            campo: vidrio && !this.plano ? (d ? C(0x161616, 0.10 + cp * 0.65) : C(0xFFFFFF, 0.30 + cp * 0.60)) : d ? C(0, 0.24) : C(0xFFFFFF, 0.75),
            acento: C(ac, 1), acento2: C(ac, d ? 0.20 : 0.14), acSel: C(ac, 0.35),
            enAcento: lum > 145 ? C(0, 0.90) : 0xFFFFFFFF, peligro: d ? 0xFFFF99A4 : 0xFFC42B1C
        }
    }
    static Dwm(h, atr, v) {
        try return DllCall("dwmapi\DwmSetWindowAttribute", "ptr", h, "int", atr, "uint*", v, "int", 4, "int")
        return -1
    }
    static win := false, porque := ""
    static UsaWindows() => this.material = "HyperGlass" && this.win
    static SinTransp() => !RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "EnableTransparency", 1)
    static Aplica(h) {
        comp := Integer(StrSplit(A_OSVersion, ".")[3]), m := this.material
        ; Igual que RustyFiles: si Windows no muestra transparencias, todos menos HyperGlass usan el mismo tono liso
        this.plano := m = "Sólido" || m != "HyperGlass" && this.motor = "Automático" && (this.falla || this.SinTransp() || comp < (m = "Acrílico" ? 22621 : 22000))
        if (m = "Acrílico" && this.motor = "Automático")   ; igual que en rustyfiles: el acrílico es un gris liso, sin nada atrás
            this.plano := true
        ; HyperGlass con el motor de Windows: el desenfoque lo pone Windows, con la placa de video. En Windows 11 22H2
        ; o más nuevo, su acrílico; antes, el de Windows 10 si este programa lo tiene. Si no, el vidrio propio
        this.win := m = "HyperGlass" && this.vidrioWin && this.motor = "Automático" && !this.SinTransp() && (comp >= 22621 || comp >= 17134 && this.HasMethod("Compo"))
        this.porque := !this.vidrioWin ? "" : this.win ? (comp >= 22621 ? "Acrílico de Windows 11 (compilación " comp ")" : "Acrílico de Windows 10 (compilación " comp ")")
            : this.SinTransp() ? "Los efectos de transparencia de Windows están apagados: se usa el propio"
            : this.motor != "Automático" ? "El origen del efecto no está en Automático: se usa el propio"
            : "Esta versión de Windows (compilación " comp ") no lo tiene: se usa el propio"
        this.Arma(), d := this.P.oscuro
        this.Dwm(h, 20, d), this.Dwm(h, 33, 2)              ; barra oscura, esquinas redondeadas
        this.Dwm(h, 35, 0xFFFFFFFE)                         ; sin el color de acento de Windows en la franja del título
        this.Dwm(h, 34, m = "HyperGlass" ? 0xFFFFFFFE : 0xFFFFFFFF)     ; HyperGlass: sin el borde fino de Windows, el programa dibuja el suyo
        this.opaco := this.plano
        tipo := m = "Mica" ? 2 : m = "Acrílico" ? 3 : m = "Mica Alt" ? 4 : 1
        entera := false
        ; HyperGlass con el motor de Windows: el desenfoque lo pone Windows (con la placa de video). Si Windows
        ; no muestra transparencias, o es muy viejo, usa el vidrio propio
        this.falso := m != "Sólido" && (this.motor = "Fondo de pantalla" || this.motor = "Automático" && m = "HyperGlass" && !this.win)
        if (this.falso || this.plano)
            tipo := 0, m := ""
        if (this.win && comp >= 22621)                      ; Windows 11: su propio acrílico, detrás de toda la ventana
            this.Dwm(h, 38, 3), entera := true
        else if (tipo > 1 && comp >= 22621)                      ; Windows 11 22H2 o posterior
            this.Dwm(h, 38, tipo), entera := true
        else {
            if (comp >= 22621)
                this.Dwm(h, 38, 1)
            if (comp >= 22000)
                this.Dwm(h, 1029, tipo = 2 || tipo = 4)
            if (comp >= 22000 && (tipo = 2 || tipo = 4))
                entera := true
            else
                this.opaco := !this.falso                   ; Windows sin este material: fondo sólido
        }
        this.entera := entera, this.Margen(h)
        DllCall("SendMessageW", "ptr", h, "uint", 0x86, "ptr", 1, "ptr", -1)     ; activa: si no, Windows pinta el material gris liso
        if (h = App.hwnd)
            Papel.Afinidad(h)
    }
    static entera := false
    static Margen(h) {                                      ; el material de Windows va detrás de toda la ventana
        mg := Buffer(16, 0)
        loop 4
            NumPut("int", this.entera ? -1 : A_Index = 3 ? 1 : 0, mg, (A_Index - 1) * 4)
        try DllCall("dwmapi\DwmExtendFrameIntoClientArea", "ptr", h, "ptr", mg)
    }
}

; ══════════════════════════ FONDO BORROSO PROPIO ══════════════════════
class Papel {
    static bmp := 0, clave := "", mon := [0, 0, 1, 1]
    static Ruta() {
        a := A_AppData "\Microsoft\Windows\Themes\TranscodedWallpaper"
        if FileExist(a)
            return a
        b := Buffer(1040, 0), DllCall("SystemParametersInfoW", "uint", 0x73, "uint", 520, "ptr", b, "uint", 0)
        return StrGet(b)
    }
    static Prepara(h) {                                     ; una copia chica y borrosa del fondo, del tamaño del monitor / 4
        mi := Buffer(40, 0), NumPut("uint", 40, mi)
        DllCall("GetMonitorInfoW", "ptr", DllCall("MonitorFromWindow", "ptr", h, "uint", 2, "ptr"), "ptr", mi)
        x := NumGet(mi, 4, "int"), y := NumGet(mi, 8, "int"), w := NumGet(mi, 12, "int") - x, al := NumGet(mi, 16, "int") - y
        k := x "|" y "|" w "|" al "|" Tema.material
        if (k = this.clave)
            return
        if this.bmp
            DllCall("gdiplus\GdipDisposeImage", "ptr", this.bmp)
        this.clave := k, this.mon := [x, y, w, al], im := 0, f := Tema.material = "HyperGlass" ? 14 : Tema.material = "Acrílico" ? 28 : 60
        sw := Max(4, w // f), sh := Max(4, al // f)
        ch := this.Nuevo(sw, sh, &g)
        c := DllCall("GetSysColor", "int", 1, "uint")
        DllCall("gdiplus\GdipGraphicsClear", "ptr", g, "uint", 0xFF000000 | (c & 255) << 16 | c & 0xFF00 | c >> 16 & 255)
        if ((r := this.Ruta()) != "" && FileExist(r) && !DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", r, "ptr*", &im) && im) {
            DllCall("gdiplus\GdipGetImageWidth", "ptr", im, "uint*", &iw := 0), DllCall("gdiplus\GdipGetImageHeight", "ptr", im, "uint*", &ih := 0)
            e := Max(sw / iw, sh / ih)                      ; ajuste «Rellenar»
            this.Copia(g, im, (sw - iw * e) / 2, (sh - ih * e) / 2, iw * e, ih * e, 0, 0, iw, ih)
            DllCall("gdiplus\GdipDisposeImage", "ptr", im)
        }
        DllCall("gdiplus\GdipDeleteGraphics", "ptr", g)
        this.bmp := this.Nuevo(w // 4, al // 4, &g), this.Copia(g, ch, 0, 0, w // 4, al // 4, 0, 0, sw, sh)
        DllCall("gdiplus\GdipDeleteGraphics", "ptr", g), DllCall("gdiplus\GdipDisposeImage", "ptr", ch)
    }
    static Nuevo(w, h, &g) {
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", w, "int", h, "int", 0, "int", 0xE200B, "ptr", 0, "ptr*", &b := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", b, "ptr*", &g := 0)
        DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 7), DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)
        return b
    }
    static Copia(g, im, x, y, w, h, sx, sy, sw, sh) {
        DllCall("gdiplus\GdipCreateImageAttributes", "ptr*", &a := 0), DllCall("gdiplus\GdipSetImageAttributesWrapMode", "ptr", a, "int", 3, "uint", 0, "int", 0)
        DllCall("gdiplus\GdipDrawImageRectRect", "ptr", g, "ptr", im, "float", x, "float", y, "float", w, "float", h
            , "float", sx, "float", sy, "float", sw, "float", sh, "int", 2, "ptr", a, "ptr", 0, "ptr", 0)
        DllCall("gdiplus\GdipDisposeImageAttributes", "ptr", a)
    }
    static hdc := 0, hbm := 0, jdc := 0, jbm := 0, jw := 0, jh := 0, lista := ""
    static Monitor(h) {
        mi := Buffer(40, 0), NumPut("uint", 40, mi)
        DllCall("GetMonitorInfoW", "ptr", DllCall("MonitorFromWindow", "ptr", h, "uint", 2, "ptr"), "ptr", mi)
        return NumGet(mi, 4, "int") "|" NumGet(mi, 8, "int") "|" NumGet(mi, 12, "int") "|" NumGet(mi, 16, "int")
    }
    static Completa() {                                     ; el fondo borroso y teñido, a tamaño real
        if this.Vivo() {                                    ; HyperGlass en vivo: lo de atrás se copia de la pantalla
            this.mon := StrSplit(this.Monitor(App.hwnd), "|"), this.mon[3] -= this.mon[1], this.mon[4] -= this.mon[2]
            if this.hdc
                DllCall("DeleteDC", "ptr", this.hdc), DllCall("DeleteObject", "ptr", this.hbm)
            this.hdc := Gfx.Seccion(this.mon[3], this.mon[4], &hb, &bits), this.hbm := hb, this.hbits := bits
            ; hasta que llegue la primera copia: el tono del tema, no negro
            DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", this.mon[3], "int", this.mon[4], "int", this.mon[3] * 4, "int", 0xE200B, "ptr", bits, "ptr*", &im := 0)
            DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", im, "ptr*", &g := 0)
            DllCall("gdiplus\GdipGraphicsClear", "ptr", g, "uint", Tema.P.oscuro ? 0xFF1C1C1C : 0xFFF3F3F3)
            DllCall("gdiplus\GdipDeleteGraphics", "ptr", g), DllCall("gdiplus\GdipDisposeImage", "ptr", im)
            this.clave := "vivo", this.reg := "", this.kPrev := ""
            return
        }
        this.Prepara(App.hwnd), w := this.mon[3], h := this.mon[4]
        if this.hdc
            DllCall("DeleteDC", "ptr", this.hdc), DllCall("DeleteObject", "ptr", this.hbm)
        this.hdc := Gfx.Seccion(w, h, &hb, &bits), this.hbm := hb, this.hbits := bits
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", w, "int", h, "int", w * 4, "int", 0xE200B, "ptr", bits, "ptr*", &im := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", im, "ptr*", &g := 0)
        DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 3), DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)
        this.Copia(g, this.bmp, 0, 0, w, h, 0, 0, w // 4, h // 4)
        d := Tema.P.oscuro, m := Tema.material
        q := m = "Mica" ? [0x202020, 0.62, 0xF3F3F3, 0.66] : m = "Mica Alt" ? [0x101010, 0.42, 0xDADADA, 0.55] : m = "Acrílico" ? [0x2C2C2C, 0.28, 0xFCFCFC, 0.36] : [0x101010, 0.05, 0xFFFFFF, 0.08]
        DllCall("gdiplus\GdipFillRectangle", "ptr", g, "ptr", Gfx.Pincel(Tema.Col(q[d ? 1 : 3], q[d ? 2 : 4])), "float", 0, "float", 0, "float", w, "float", h)
        DllCall("gdiplus\GdipFlush", "ptr", g, "int", 1), DllCall("gdiplus\GdipDeleteGraphics", "ptr", g), DllCall("gdiplus\GdipDisposeImage", "ptr", im)
    }
    ; px, py: posición en pantalla para la que se arma (si no, la actual)
    static Junta(x, y, w, h, px := "", py := "") {          ; fondo + interfaz de una zona. Devuelve el DC listo para mostrar
        Critical
        if (this.ocupado || this.juntando) && this.jdc      ; se metió en el medio de otra: usa lo que ya está armado
            return this.jdc
        this.juntando := true
        try
            return this.Junta2(x, y, w, h, px, py)
        finally
            this.juntando := false
    }
    static juntando := false
    static Junta2(x, y, w, h, px, py) {
        k := this.Llave(App.hwnd)
        if (k != this.lista || this.clave = "")
            this.Completa(), this.lista := k
        if (this.jw != Gfx.w || this.jh != Gfx.h) {
            if this.jdc
                DllCall("DeleteDC", "ptr", this.jdc), DllCall("DeleteObject", "ptr", this.jbm)
            this.jdc := Gfx.Seccion(Gfx.w, Gfx.h, &hb, &bits), this.jbm := hb, this.jw := Gfx.w, this.jh := Gfx.h
        }
        if (px = "")
            b := Buffer(8, 0), DllCall("ClientToScreen", "ptr", App.hwnd, "ptr", b), px := NumGet(b, 0, "int"), py := NumGet(b, 4, "int")
        if (this.Vivo() && !this.moviendo && this.reg != px "|" py "|" Gfx.w "|" Gfx.h "|" this.Ajustes())
            this.Captura(px, py)
        sx := px - this.mon[1] + x, sy := py - this.mon[2] + y
        if (sx < 0 || sy < 0 || sx + w > this.mon[3] || sy + h > this.mon[4])
            DllCall("PatBlt", "ptr", this.jdc, "int", x, "int", y, "int", w, "int", h, "uint", 0x42)
        DllCall("BitBlt", "ptr", this.jdc, "int", x, "int", y, "int", w, "int", h, "ptr", this.hdc, "int", sx, "int", sy, "uint", 0xCC0020)
        DllCall("gdi32\GdiAlphaBlend", "ptr", this.jdc, "int", x, "int", y, "int", w, "int", h, "ptr", Gfx.hdc, "int", x, "int", y, "int", w, "int", h, "uint", 0x01FF0000)
        return this.jdc
    }
    ; ── HyperGlass en vivo: copia lo que hay detrás de la ventana (íconos y otras ventanas) ──
    ; La ventana se excluye de las capturas de pantalla, así la copia muestra lo que tapa.
    static hbits := 0, reg := "", kPrev := "", fVive := 0, fuente := 0
    static cdc := 0, cbm := 0, cw := 0, ch := 0, sdc := 0, sbm := 0, sbits := 0, sAw := 0, sAh := 0, tdc := 0, tbm := 0, prev := Buffer(0), ocupado := false
    static vivoOk := Integer(StrSplit(A_OSVersion, ".")[3]) >= 19041          ; Windows 10 2004 o posterior
    static Llave(h) => this.Monitor(h) "|" Tema.material "|" Tema.P.oscuro "|" (this.Vivo() ? 1 : 0)      ; si cambia, hay que rehacer el fondo
    static Vivo() => this.vivoOk && Tema.vivo && Tema.falso && Tema.material = "HyperGlass"
    ; Para copiar lo de atrás, la ventana se saca de las capturas (afinidad). Solo se hace mientras
    ; el vidrio se está actualizando: si la ventana no está al frente, o justo antes de una captura
    ; de pantalla (Win+Mayús+S o Impr Pant), se vuelve a mostrar con la última imagen del vidrio.
    static afin := false, afinT := 0, pausa := 0, conTeclas := false      ; ojo: «teclas» chocaría con el método Teclas
    static PonAfin(h, on) {
        if (on = this.afin)
            return true
        if this.fuente                                      ; pruebas: no hace falta sacarla de las capturas
            return (this.afin := on, true)
        if !DllCall("SetWindowDisplayAffinity", "ptr", h, "uint", on ? 0x11 : 0) {
            if on
                this.vivoOk := false                        ; este Windows no lo deja: queda el fondo de pantalla
            return false
        }
        this.afin := on, this.afinT := A_TickCount + 150    ; Windows tarda un par de cuadros en aplicarlo
        return true
    }
    static moviendo := false, conMover := false
    static MMover(w, l, m, h) {                             ; 0x231 empieza a arrastrar · 0x232 lo suelta
        if (h != App.hwnd || !this.Vivo())
            return
        Critical
        b := Buffer(8, 0), DllCall("ClientToScreen", "ptr", h, "ptr", b), px := NumGet(b, 0, "int"), py := NumGet(b, 4, "int")
        if (m = 0x231) {
            this.moviendo := false
            ; (se probó copiar en cada movimiento: con el procesador no llega a tiempo, quedan copias fantasma y se traba)
            if this.Captura(px, py, true)                   ; todo el monitor de una vez; si no se pudo, sigue copiando en cada movimiento
                this.moviendo := true, this.kPrev := ""
        } else if this.moviendo {
            this.moviendo := false, this.reg := "", this.kPrev := ""
            this.Junta(0, 0, Gfx.w, Gfx.h, px, py)          ; vuelve a copiar solo lo de atrás, con la refracción
            dc := DllCall("GetDCEx", "ptr", h, "ptr", 0, "uint", 0xA, "ptr")
            DllCall("BitBlt", "ptr", dc, "int", 0, "int", 0, "int", Gfx.w, "int", Gfx.h, "ptr", this.jdc, "int", 0, "int", 0, "uint", 0xCC0020)
            DllCall("ReleaseDC", "ptr", h, "ptr", dc)
        }
    }
    static PuedeCopiar() => this.fuente || this.afin && A_TickCount >= this.afinT
    static Afinidad(h) {
        on := this.Vivo()
        if (on && !this.PonAfin(h, true))
            on := false
        if (!on && !this.fuente)                            ; sin vidrio propio: siempre vuelve a salir en las capturas
            DllCall("SetWindowDisplayAffinity", "ptr", h, "uint", 0), this.afin := false
        if !this.fVive
            this.fVive := ObjBindMethod(this, "Vive")
        SetTimer(this.fVive, on ? 120 : 0), this.clave := "", this.reg := "", this.Teclas(on)
        if (on && !this.conMover)
            OnMessage(0x231, ObjBindMethod(this, "MMover")), OnMessage(0x232, ObjBindMethod(this, "MMover")), this.conMover := true
    }
    static Teclas(on) {                                     ; atajos de captura de pantalla de Windows
        if (on = this.conTeclas)
            return
        for t in ["$#+s", "$PrintScreen", "$#PrintScreen", "$!PrintScreen"]
            try Hotkey(t, ObjBindMethod(this, "Foto", SubStr(t, 2)), on ? "On" : "Off")
        this.conTeclas := on
    }
    static Foto(tecla, *) {                                 ; antes de la captura, la ventana vuelve a aparecer
        this.pausa := A_TickCount + 3000
        if this.afin {
            this.PonAfin(App.hwnd, false)
            loop 2
                try DllCall("dwmapi\DwmFlush")
        }
        SendInput(tecla = "#+s" ? "{Blind}s" : "{Blind}{PrintScreen}")
    }
    static Ajustes() => Tema.escarcha "|" Tema.tinte "|" Tema.refraccion "|" Tema.saturacion "|" Tema.capa "|" Tema.P.oscuro "|" Tema.tono "|" (Tema.refMax && DllCall("IsZoomed", "ptr", App.hwnd))
    static Vive() {                                         ; cada 120 ms: si cambió lo de atrás, lo vuelve a mostrar
        Critical                                            ; sin esto, un dibujo podía meterse en el medio y cambiar las superficies que se están usando
        h := App.hwnd
        if (!this.Vivo() || !Gfx.g || !DllCall("IsWindowVisible", "ptr", h) || DllCall("IsIconic", "ptr", h))
            return
        if (A_TickCount < this.pausa)                      ; se está sacando una captura de pantalla
            return
        if (Tema.congela && DllCall("GetForegroundWindow", "ptr") != h)
            return this.PonAfin(h, false)                   ; congelado: no copia nada, así que puede salir en las capturas
        if !this.afin
            return this.PonAfin(h, true)                    ; volvió al frente: la saca de las capturas y espera a que se aplique
        if (App.pintando || App.sucio != "" || GetKeyState("LButton", "P") && App.HasOwnProp("arrastre") && App.arrastre)
            return
        b := Buffer(8, 0), DllCall("ClientToScreen", "ptr", h, "ptr", b), px := NumGet(b, 0, "int"), py := NumGet(b, 4, "int")
        if (this.Llave(h) != this.lista || this.clave = "")
            return App.Refresca()
        if !this.Captura(px, py)
            return
        this.Junta(0, 0, Gfx.w, Gfx.h, px, py)
        dc := DllCall("GetDCEx", "ptr", h, "ptr", 0, "uint", 0xA, "ptr")
        DllCall("BitBlt", "ptr", dc, "int", 0, "int", 0, "int", Gfx.w, "int", Gfx.h, "ptr", this.jdc, "int", 0, "int", 0, "uint", 0xCC0020)
        DllCall("ReleaseDC", "ptr", h, "ptr", dc)
    }
    static Suelta(dc, bm) {
        if dc
            DllCall("DeleteDC", "ptr", dc), DllCall("DeleteObject", "ptr", bm)
    }
    ; Copia la zona de la ventana (con margen), la desenfoca, la tiñe y la deja en el fondo.
    ; Devuelve false si lo de atrás no cambió desde la última vez.
    static Captura(px, py, todo := false) {
        Critical
        if this.ocupado                                     ; nunca dos a la vez: la segunda usaría superficies que la primera está cambiando
            return false
        this.ocupado := true
        try
            return this.Captura2(px, py, todo)
        finally
            this.ocupado := false
    }
    ; todo: copia el monitor entero (al empezar a arrastrar), para mover la ventana sin volver a copiar
    static Captura2(px, py, todo := false) {
        if !this.PuedeCopiar()                              ; la ventana todavía sale en la pantalla copiada: se copiaría a sí misma
            return false
        mx := this.mon[1], my := this.mon[2], ww := Gfx.w, wh := Gfx.h, m := 64
        x0 := Max(mx, px - m), y0 := Max(my, py - m), x1 := Min(mx + this.mon[3], px + ww + m), y1 := Min(my + this.mon[4], py + wh + m)
        if todo
            x0 := mx, y0 := my, x1 := mx + this.mon[3], y1 := my + this.mon[4]
        rw := x1 - x0, rh := y1 - y0
        if (rw <= 0 || rh <= 0)
            return false
        if (rw > this.cw || rh > this.ch)
            this.Suelta(this.cdc, this.cbm), this.cw := Max(rw, this.cw), this.ch := Max(rh, this.ch), this.cdc := Gfx.Seccion(this.cw, this.ch, &hb, &bits), this.cbm := hb
        pan := this.fuente || DllCall("GetDC", "ptr", 0, "ptr")              ; fuente: solo para las pruebas
        DllCall("BitBlt", "ptr", this.cdc, "int", 0, "int", 0, "int", rw, "int", rh, "ptr", pan, "int", x0, "int", y0, "uint", 0x40CC0020)
        if !this.fuente
            DllCall("ReleaseDC", "ptr", 0, "ptr", pan)
        ; se trabaja a la mitad del tamaño: alcanza para el desenfoque y es cuatro veces más rápido
        sw := Max(2, Ceil(rw / 2)), sh := Max(2, Ceil(rh / 2))
        if (sw > this.sAw || sh > this.sAh) {                ; solo cambia si la zona crece, nunca al mover la escarcha
            aw := Max(sw, Ceil(this.cw / 2) + 2), ah := Max(sh, Ceil(this.ch / 2) + 2)
            this.Suelta(this.sdc, this.sbm), this.Suelta(this.tdc, this.tbm), this.sdc := this.tdc := 0
            this.sdc := Gfx.Seccion(aw, ah, &hb, &bits), this.sbm := hb, this.sbits := bits
            this.tdc := Gfx.Seccion(aw, ah, &hb2, &bits2), this.tbm := hb2
            if (!bits || !bits2) {
                this.Suelta(this.sdc, this.sbm), this.Suelta(this.tdc, this.tbm), this.sdc := this.tdc := this.sAw := this.sAh := 0
                return false
            }
            this.sAw := aw, this.sAh := ah, this.prev := Buffer(aw * ah * 4, 0)
        }
        DllCall("SetStretchBltMode", "ptr", this.sdc, "int", 4), DllCall("SetBrushOrgEx", "ptr", this.sdc, "int", 0, "int", 0, "ptr", 0)
        DllCall("StretchBlt", "ptr", this.sdc, "int", 0, "int", 0, "int", sw, "int", sh, "ptr", this.cdc, "int", 0, "int", 0, "int", rw, "int", rh, "uint", 0xCC0020)
        DllCall("GdiFlush")
        aj := this.Ajustes(), k := x0 "|" y0 "|" rw "|" rh "|" px "|" py "|" ww "|" wh "|" aj, n := this.sAw * 4 * sh
        if (!todo && k == this.kPrev && DllCall("ntdll\RtlCompareMemory", "ptr", this.sbits, "ptr", this.prev, "uptr", n, "uptr") = n)
            return (this.reg := px "|" py "|" ww "|" wh "|" aj, false)
        DllCall("RtlMoveMemory", "ptr", this.prev, "ptr", this.sbits, "uptr", n), this.kPrev := k
        this.Desenfoca(sw, sh, Round(Tema.escarcha / 100 * 24))
        ; agranda lo chico sobre el fondo, con saturación y tinte
        mw := this.mon[3], mh := this.mon[4]
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", mw, "int", mh, "int", mw * 4, "int", 0xE200B, "ptr", this.hbits, "ptr*", &dst := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", dst, "ptr*", &g := 0)
        DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 7), DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)
        DllCall("gdiplus\GdipSetCompositingMode", "ptr", g, "int", 1)
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", sw, "int", sh, "int", this.sAw * 4, "int", 0x22009, "ptr", this.sbits, "ptr*", &src := 0)
        at := this.Matriz()
        dx := x0 - mx, dy := y0 - my
        DllCall("gdiplus\GdipDrawImageRectRect", "ptr", g, "ptr", src, "float", dx, "float", dy, "float", rw, "float", rh
            , "float", 0, "float", 0, "float", sw, "float", sh, "int", 2, "ptr", at, "ptr", 0, "ptr", 0)
        DllCall("gdiplus\GdipSetCompositingMode", "ptr", g, "int", 0)
        d := Tema.P.oscuro, sx := rw / sw, sy := rh / sh     ; píxeles de pantalla por píxel chico
        ; refracción: en los bordes se ve lo que hay un poco más afuera, como a través de un vidrio grueso
        if (!todo && Tema.refraccion > 0 && !(Tema.refMax && DllCall("IsZoomed", "ptr", App.hwnd))) {
            b := Round((5 + Tema.refraccion / 100 * 17) * Gfx.esc), e := 1 + Tema.refraccion / 100 * 2.5, wx := px - x0, wy := py - y0
            DllCall("gdiplus\GdipSetCompositingMode", "ptr", g, "int", 1)
            for q in [[wx, wy, b, wh, wx - b * (e - 1), wy, b * e, wh], [wx + ww - b, wy, b, wh, wx + ww - b, wy, b * e, wh]
                , [wx, wy, ww, b, wx, wy - b * (e - 1), ww, b * e], [wx, wy + wh - b, ww, b, wx, wy + wh - b, ww, b * e]]
                DllCall("gdiplus\GdipDrawImageRectRect", "ptr", g, "ptr", src, "float", q[1] + dx, "float", q[2] + dy, "float", q[3], "float", q[4]
                    , "float", q[5] / sx, "float", q[6] / sy, "float", q[7] / sx, "float", q[8] / sy, "int", 2, "ptr", at, "ptr", 0, "ptr", 0)
            DllCall("gdiplus\GdipSetCompositingMode", "ptr", g, "int", 0)
            a := Round(Tema.refraccion / 100 * (d ? 70 : 110)) << 24 | 0xFFFFFF
            for q in [[wx, wy, b, wh, 0, a, 0], [wx + ww - b, wy, b, wh, 0, 0, a], [wx, wy, ww, b, 1, a, 0], [wx, wy + wh - b, ww, b, 1, 0, a]] {
                DllCall("gdiplus\GdipCreateLineBrushFromRect", "ptr", Gfx.RectF(q[1] + dx - 1, q[2] + dy - 1, q[3] + 2, q[4] + 2), "uint", q[6], "uint", q[7], "int", q[5], "int", 0, "ptr*", &br := 0)
                DllCall("gdiplus\GdipFillRectangle", "ptr", g, "ptr", br, "float", q[1] + dx, "float", q[2] + dy, "float", q[3], "float", q[4])
                DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
            }
        }
        DllCall("gdiplus\GdipDisposeImageAttributes", "ptr", at), DllCall("gdiplus\GdipDisposeImage", "ptr", src)
        DllCall("gdiplus\GdipFlush", "ptr", g, "int", 1), DllCall("gdiplus\GdipDeleteGraphics", "ptr", g), DllCall("gdiplus\GdipDisposeImage", "ptr", dst)
        DllCall("GdiFlush")
        this.reg := px "|" py "|" ww "|" wh "|" aj
        return true
    }
    ; Desenfoque parejo con GDI puro (anda igual en cualquier equipo): cada pasada promedia
    ; la imagen con una copia corrida 1, 2, 4, 8… píxeles, para un lado y para el otro.
    ; Juntas dan una campana suave, sin cuadraditos.
    static Desenfoca(w, h, r) {
        a := this.sdc, c := this.tdc, s := 1
        while (s <= r && s < w && s < h) {
            for q in [[0, 0, s, 0], [s, 0, 0, 0], [0, 0, 0, s], [0, s, 0, 0]] {      ; derecha, izquierda, abajo, arriba
                hz := A_Index <= 2
                DllCall("BitBlt", "ptr", c, "int", 0, "int", 0, "int", w, "int", h, "ptr", a, "int", 0, "int", 0, "uint", 0xCC0020)
                DllCall("gdi32\GdiAlphaBlend", "ptr", a, "int", q[1], "int", q[2], "int", w - (hz ? s : 0), "int", h - (hz ? 0 : s)
                    , "ptr", c, "int", q[3], "int", q[4], "int", w - (hz ? s : 0), "int", h - (hz ? 0 : s), "uint", 0x800000)
            }
            s *= 2
        }
        DllCall("GdiFlush")
    }
    ; saturación y tinte en una sola matriz de color: sale = k · (saturado) + (1 − k) · tono
    static Matriz() {
        s := Tema.saturacion / 100 * 2, d := Tema.P.oscuro
        k := 1 - Tema.tinte / 100 * (d ? 0.85 : 0.9)
        tn := d ? (Tema.tono = "Grafito" ? 0x202226 : 0x1C1C1C) : 0xF3F3F3
        T := [(tn >> 16 & 255) / 255, (tn >> 8 & 255) / 255, (tn & 255) / 255], L := [0.2126, 0.7152, 0.0722]
        m := Buffer(100, 0)
        loop 3 {
            i := A_Index
            loop 3
                NumPut("float", k * ((1 - s) * L[i] + (A_Index = i ? s : 0)), m, ((i - 1) * 5 + A_Index - 1) * 4)
        }
        loop 3
            NumPut("float", (1 - k) * T[A_Index], m, (20 + A_Index - 1) * 4)
        NumPut("float", 1, m, 23 * 4)                       ; opaco siempre
        DllCall("gdiplus\GdipCreateImageAttributes", "ptr*", &a := 0)
        DllCall("gdiplus\GdipSetImageAttributesWrapMode", "ptr", a, "int", 3, "uint", 0, "int", 0)
        DllCall("gdiplus\GdipSetImageAttributesColorMatrix", "ptr", a, "int", 0, "int", 1, "ptr", m, "ptr", 0, "int", 0)
        return a
    }

}

; ══════════════════════════ CAMPOS CHICOS ═════════════════════════════
class Ed {
    __New(t := "", calc := false) {
        this.t := t, this.c := StrLen(t), this.a := this.c, this.calc := calc
        this.des := 0, this.ox := 0, this.tam := 15, this.f := "n", this.undo := []
    }
    Pon(t) {
        this.Guarda()
        this.t := t, this.c := this.a := StrLen(t)
    }
    Guarda() {
        if (!this.undo.Length || this.undo[-1] !== this.t)
            this.undo.Push(this.t)
        if (this.undo.Length > 60)
            this.undo.RemoveAt(1)
    }
    Deshace() {
        while this.undo.Length {
            t := this.undo.Pop()
            if (t !== this.t) {
                this.t := t, this.c := this.a := StrLen(t)
                return
            }
        }
    }
    Sel => SubStr(this.t, Min(this.a, this.c) + 1, Abs(this.a - this.c))
    Izq => SubStr(this.t, 1, this.c)
    Quita() {
        if (this.a = this.c)
            return false
        i := Min(this.a, this.c), f := Max(this.a, this.c)
        this.t := SubStr(this.t, 1, i) SubStr(this.t, f + 1), this.c := this.a := i
        return true
    }
    Mete(s) {
        this.Guarda(), this.Quita()
        this.t := SubStr(this.t, 1, this.c) s SubStr(this.t, this.c + 1)
        this.c += StrLen(s), this.a := this.c
    }
    Pieza() => this.c > 1 && (NumGet(StrPtr(this.t), (this.c - 2) * 2, "ushort") & 0xFC00) = 0xD800 ? 2 : this.c > 0 ? 1 : 0
    Atras() {
        this.Guarda()
        if !this.Quita() {
            n := this.Pieza()
            this.t := SubStr(this.t, 1, this.c - n) SubStr(this.t, this.c + 1), this.c -= n, this.a := this.c
        }
    }
    Supr() {
        this.Guarda()
        if !this.Quita()
            this.t := SubStr(this.t, 1, this.c) SubStr(this.t, this.c + 2)
    }
    Mueve(p, may) {
        p := Max(0, Min(StrLen(this.t), p)), d := p > this.c ? 1 : -1       ; sin quedar en medio de un emoji
        this.c := p && p < StrLen(this.t) && (NumGet(StrPtr(this.t), p * 2, "ushort") & 0xFC00) = 0xDC00 ? p + d : p
        if !may
            this.a := this.c
    }
    PosDe(x) {                                              ; índice del texto bajo el mouse
        x -= this.ox, prev := 0
        loop StrLen(this.t) {
            w := Gfx.MideC(SubStr(this.t, 1, A_Index), this.tam, this.f)
            if (x < (prev + w) / 2)
                return A_Index - 1
            prev := w
        }
        return StrLen(this.t)
    }
    Dibuja(x, y, w, h, tam, f, col, der, foco) {
        P := Tema.P
        this.tam := tam, this.f := f
        tot := Gfx.MideC(this.t, tam, f), xc := Gfx.MideC(this.Izq, tam, f)
        if (tot <= w - 2)
            ox := der ? x + w - tot - 2 : x
        else {
            this.des := Max(xc - w + 4, Min(this.des, xc))
            this.des := Max(0, Min(this.des, tot - w + 4)), ox := x - this.des
        }
        this.ox := ox
        App.Clip(x - 1, y, w + 2, h)
        if (foco && this.a != this.c) {
            xa := Gfx.MideC(SubStr(this.t, 1, this.a), tam, f)
            Gfx.Caja(ox + Min(xa, xc), y + h / 2 - tam * 0.7, Abs(xa - xc), tam * 1.4, 3, P.acSel)
        }
        Gfx.TextoC(this.t, ox, y, tot + 20, h, tam, col, 0, f)
        if (foco && App.parpadeo && this.a = this.c)
            Gfx.Linea(ox + xc + 0.5, y + h / 2 - tam * 0.62, ox + xc + 0.5, y + h / 2 + tam * 0.62, P.acento, 1.5)
        App.ClipFin()
    }
}

; ══════════════════════════ ACTUALIZACIONES ═══════════════════════════
; Cada tanto (se elige en Ajustes) mira en GitHub cuál es el último release del programa. Solo avisa: instalar lo decide cada uno.
class Actualiza {
    static web := "https://esqueletonbxapp.netlify.app/", api := "https://api.github.com/repos/", gh := "https://github.com/", via := 1, clave := "", cada := "abrir", est := "", nueva := "", nov := "", arch := "", falla := "", cuando := "", h := 0, t0 := 0, manual := false
    static cadas := ["abrir", "hora", "dia", "semana", "nunca"], cadaT := ["Cada vez que lo abro", "Cada hora", "Una vez por día", "Una vez por semana", "Nunca"]
    static Repo => "EsqueletonBX/" RegExReplace(this.clave, "Modern[oa]$", "-$0")       ; Calculadora-Moderna, Bloc-Moderno, Grabadora-Moderna
    static Cfg => App.dir "\config.ini"
    static Temp => A_Temp "\" this.clave "-Instalador.exe"
    static Ini(clave, buscar := true) {
        this.clave := clave, this.cada := IniRead(this.Cfg, "actualizaciones", "cada", IniRead(this.Cfg, "actualizaciones", "sola", 1) = 0 ? "nunca" : "abrir"), this.cuando := IniRead(this.Cfg, "actualizaciones", "cuando", "")
        this.fMira := ObjBindMethod(this, "Mira"), v := IniRead(this.Cfg, "actualizaciones", "version", "")
        try FileDelete(this.Temp)                           ; el instalador de la actualización anterior
        if (v != App.version)
            this.Anota("version", App.version), v != "" && VerCompare(App.version, v) > 0 ? App.Aviso("Listo: se actualizó a la versión " App.version) : 0
        if !this.Cual
            this.cada := "abrir"
        if buscar
            SetTimer(ObjBindMethod(this, "Turno", true), -1200), SetTimer(ObjBindMethod(this, "Turno"), 3600000)
    }
    static Anota(k, v) {
        try DirCreate(App.dir), IniWrite(v, this.Cfg, "actualizaciones", k)
    }
    static Cual {                                           ; lugar de la opción elegida en la lista
        get {
            for k in this.cadas
                if (k = this.cada)
                    return A_Index
            return 0
        }
    }
    static Turno(abre := false) {                           ; ¿ya toca buscar?
        m := 99999
        if (this.cuando != "")                              ; vacía, AutoHotkey la toma como «ahora»
            try m := DateDiff(A_Now, this.cuando, "Minutes")
        if (abre && (p := IniRead(this.Cfg, "actualizaciones", "pendiente", "")) != "" && VerCompare(p, App.version) > 0)
            m := 99999                                      ; ya se había encontrado una y quedó sin instalar
        cada := Map("abrir", abre ? 0 : 1200, "hora", 55, "dia", 1200, "semana", 9900)
        if (this.cada != "nunca" && (m >= cada[this.cada] || m < 0) && !this.h)
            this.Busca()
    }
    static AlVolver() {                                     ; ya estaba abierto y se trajo adelante: cuenta como abrirlo
        if (this.cada = "abrir" && this.clave != "" && !this.h && (!this.t0 || A_TickCount - this.t0 >= 600000))
            this.Busca()                                    ; como mucho cada 10 minutos, para que GitHub no lo corte
    }
    static PonCada(i) => (this.cada := this.cadas[i], this.Anota("cada", this.cada), App.Refresca(), this.Turno())
    static DetCada => this.cada = "nunca" ? "Está apagado: podés buscarlas con el botón de arriba" : "Sin enviar datos tuyos. Solo avisa: vos elegís cuándo instalar"
    static Pide(via) {                                      ; 1: datos del release · 2: la página del último release, por si GitHub limita lo primero
        this.via := via
        try {
            this.h := ComObject("WinHttp.WinHttpRequest.5.1"), this.h.SetTimeouts(15000, 15000, 15000, 60000)
            this.h.Open("GET", via = 1 ? this.api this.Repo "/releases/latest" : this.gh this.Repo "/releases/latest", true)
            this.h.SetRequestHeader("User-Agent", this.clave "/" App.version), this.h.SetRequestHeader("Cache-Control", "no-cache")
            if (via = 1)
                this.h.SetRequestHeader("Accept", "application/vnd.github+json")
            this.h.Send(), this.t0 := A_TickCount, SetTimer(this.fMira, 200)
        } catch
            this.Mal("No se pudo conectar. Revisá internet")
        App.Refresca()
    }
    static Busca(manual := false, *) {
        if this.h
            return
        this.manual := manual, this.est := "busca", this.falla := "", this.Pide(1)
    }
    static Mal(t) {
        SetTimer(this.fMira, 0), this.h := 0, this.falla := t, this.est := this.nueva != "" ? "hay" : this.manual ? "falla" : "", App.Refresca()
        if (t != "" && this.manual && App.vista != "ajus")
            App.Aviso(t)
    }
    static Mira() {                                         ; espera sin trabar la ventana
        s := 0, t := ""
        try {
            this.h.WaitForResponse(0)
            try s := this.h.Status
        } catch
            return this.Mal("No se pudo conectar. Revisá internet")
        if (s = 200)
            try b := this.h.ResponseBody, t := Trim(StrGet(NumGet(ComObjValue(b), 8 + A_PtrSize, "ptr"), b.MaxIndex() + 1, "UTF-8"), " `t`r`n")
        if (!s || this.via = 1 && s = 200 && !(SubStr(t, -1) = "}" && InStr(t, '"body"'))) {      ; todavía no llegó, o llegó una parte
            if (A_TickCount - this.t0 > 25000)
                this.Mal(s ? "GitHub no trajo los datos esperados" : "Tardó demasiado. Probá de nuevo más tarde")
            return
        }
        SetTimer(this.fMira, 0), dir := ""
        try dir := this.h.Option[1]                         ; la dirección a la que llevó «latest» termina en el número de versión
        this.h := 0
        if (this.via = 1 && s = 200)
            return this.Lee(t)
        if (this.via = 1 && s != 404)
            return this.Pide(2)
        if (s = 200 && (RegExMatch(dir, "/releases/tag/([^/?#]*?(\d+(?:\.\d+)+))$", &v) || RegExMatch(t, "/\Q" this.Repo "\E/releases/tag/([^/?#`"&<> ]*?(\d+(?:\.\d+)+))[`"&]", &v)))
            return this.Compara(v[2], "", this.gh this.Repo "/releases/download/" v[1] "/" this.clave "-Instalador.exe")
        this.Mal(s = 404 || s = 200 ? "Todavía no hay versiones publicadas" : "GitHub no respondió bien (" s "). Probá más tarde")
    }
    static Lee(t) {
        if !RegExMatch(t, '"tag_name"\s*:\s*"[^"]*?(\d+(?:\.\d+)+)"', &v)
            return this.Mal("GitHub no trajo los datos esperados")
        u := RegExMatch(t, '"browser_download_url"\s*:\s*"([^"\\]+/' this.clave '-Instalador\.exe)"', &a) && InStr(a[1], this.gh this.Repo "/") = 1 ? a[1] : ""
        this.Compara(v[1], RegExMatch(t, '"body"\s*:\s*"((?:[^"\\]++|\\.)*+)"', &n) ? this.Renglon(n[1]) : "", u)
    }
    static Renglon(s) {                                     ; el primer renglón del texto del release, sin las marcas de formato
        for q in StrSplit(StrReplace(StrReplace(s, "\\", Chr(1)), "\r", "\n"), "\n") {
            while RegExMatch(q, "\\u([0-9a-fA-F]{4})", &u)
                q := StrReplace(q, u[0], Chr(Integer("0x" u[1])))
            q := StrReplace(StrReplace(StrReplace(q, '\"', '"'), "\/", "/"), Chr(1), "\")
            q := Trim(RegExReplace(RegExReplace(Trim(q), "^(?:#+|[-*•])\s+"), "\*\*|``"))
            if (q != "")
                return StrLen(q) > 100 ? RTrim(SubStr(q, 1, 99)) "…" : q
        }
        return ""
    }
    static Compara(v, nov, u) {
        this.cuando := A_Now, this.Anota("cuando", A_Now)
        if (u = "" || VerCompare(v, App.version) <= 0) {    ; sin instalador adjunto, todavía no está lista
            this.nueva := "", this.est := "dia", App.Refresca()
            return
        }
        this.Anota("pendiente", v), otra := this.nueva != v, this.nueva := v, this.nov := nov, this.arch := u, this.est := "hay", App.Refresca()
        if (!this.manual && otra)
            App.Aviso("Hay una versión nueva, la " v ". Tocá el botón de arriba para actualizar")
    }
    static Puesta => A_IsCompiled && InStr(A_ScriptFullPath, EnvGet("LOCALAPPDATA") "\Programs\") = 1
    static Instala(*) {
        if !this.Puesta {                                   ; se usa sin instalar: la baja de la página
            try Run(this.web)
            return
        }
        if (this.h || !App.PuedeCerrar())
            return
        this.manual := true, this.falla := "", this.est := "baja", this.h := 1, App.Refresca()
        SetTimer(() => this.Baja(), -50)                    ; primero que se vea «Descargando…»
    }
    static Baja() {
        try FileDelete(this.Temp)
        try Download("*0 " this.arch, this.Temp)      ; la ventana sigue respondiendo mientras baja
        catch
            return this.Mal("No se pudo descargar. Revisá internet")
        this.h := 0
        if !this.Sana(this.Temp) {
            try FileDelete(this.Temp)
            return this.Mal("La descarga llegó incompleta. Probá de nuevo más tarde")
        }
        if !App.PuedeCerrar()                               ; empezó a usarlo mientras bajaba
            return this.Mal("")
        try Run('"' this.Temp '" /silencioso /abrir')
        catch
            return this.Mal("Windows no dejó abrir el instalador")
        App.CierraYa()
    }
    static Sana(f) {                                        ; ¿es el instalador de esa versión, y está entero?
        try {
            b := FileRead(f, "RAW"), p := NumGet(b, 60, "uint"), n := NumGet(b, p + 6, "ushort"), s := p + 24 + NumGet(b, p + 20, "ushort"), fin := 0
            if (NumGet(b, 0, "ushort") != 0x5A4D || NumGet(b, p, "uint") != 0x4550)
                return false
            loop n
                fin := Max(fin, NumGet(b, s + (A_Index - 1) * 40 + 16, "uint") + NumGet(b, s + (A_Index - 1) * 40 + 20, "uint"))
            return b.Size >= fin && VerCompare(FileGetVersion(f), this.nueva ".0") = 0
        }
        return false
    }
    ; ── En la página de Ajustes ────────────────────────────────────────
    static Titulo => this.est = "hay" || this.est = "baja" ? "Versión " this.nueva " disponible" : this.est = "dia" ? "Tenés la última versión" : "Versión " App.version
    static Detalle {
        get {
            if (this.falla != "")
                return this.falla
            if (this.est = "hay")
                return this.nov != "" ? this.nov : "Tarda unos segundos y se vuelve a abrir sola"
            if (this.est = "baja")
                return "Cuando termine, se cierra y se vuelve a abrir ya actualizado"
            return this.cuando = "" ? "Todavía no se buscaron actualizaciones" : "Última búsqueda: " FormatTime(this.cuando, "dd/MM/yyyy HH:mm")
        }
    }
    ; botón arriba de la ventana, mientras haya una versión nueva. xd: borde derecho. Devuelve lo que ocupa
    static Arriba(xd, y, corto := false) {
        if (this.nueva = "" || App.vista = "ajus")
            return 0
        P := Tema.P, id := "act.p", oc := this.est = "baja", t := oc ? "Descargando…" : corto ? "Actualizar" : "Actualizar a la " this.nueva
        w := Ceil(Gfx.Mide(t, 13, "s")) + 24, x := xd - w
        App.Fondo(id, x, y, w, 26, 6, oc ? P.num : P.acento), Gfx.Texto(t, x, y - 1, w, 26, 13, oc ? P.texto3 : P.enAcento, 1, "s", true)
        App.Hit(id, x, y, w, 26, oc ? 0 : () => SetTimer(() => this.Instala(), -1))
        return w + 10
    }
    static Boton(x, y, w) {
        P := Tema.P, id := "act.b", hay := this.est = "hay", oc := this.h != 0
        t := this.est = "busca" ? "Buscando…" : this.est = "baja" ? "Descargando…" : hay ? "Actualizar ahora" : "Buscar actualizaciones"
        App.Fondo(id, x, y, w, 36, 6, hay ? P.acento : P.num), Gfx.Borde(x, y, w, 36, 6, P.borde), Gfx.Texto(t, x, y - 1, w, 36, 13.5, hay ? P.enAcento : oc ? P.texto3 : P.texto, 1, hay ? "s" : "n", true)
        App.Hit(id, x, y, w, 36, oc ? 0 : hay ? () => SetTimer(() => this.Instala(), -1) : () => this.Busca(true))
    }
}
; ══════════════════════════ DESPLAZAMIENTO SUAVE ══════════════════════
class Rueda {
    static meta := Map(), pos := Map(), puesto := Map(), anda := false, fn := 0, propio := false
    static tira := 0, fPre := 0                             ; tira: toda la página de Ajustes ya dibujada, a lo largo
    static Gira(k, d) {                                     ; k: lista o página · d: cuánto se mueve
        mx := App.lim[k].max, a := App.scr.Get(k, 0)
        if !App.animV {
            App.scr[k] := Max(0, Min(mx, a + d))
            if !this.Muestra(k)
                App.Refresca()
            return
        }
        if !this.meta.Has(k)
            App.scr[k] := a := Round(a * Gfx.esc) / Gfx.esc, this.meta[k] := a, this.pos[k] := a, this.puesto[k] := a
        this.meta[k] := Max(0, Min(mx, this.meta[k] + d))
        if this.anda
            return
        if !this.fn
            this.fn := ObjBindMethod(this, "Corre")
        this.anda := true, SetTimer(this.fn, -1)
    }
    static Ms() {
        static f := (DllCall("QueryPerformanceFrequency", "int64*", &q := 0), q)
        DllCall("QueryPerformanceCounter", "int64*", &t := 0)
        return t / f * 1000
    }
    static Corre() {                                        ; un paso por cada cuadro de la pantalla, hasta llegar
        Critical("Off")
        t := this.Ms() - 12, listo := true
        try while this.meta.Count {
            ah := this.Ms()
            if (App.sucio = "" || ah - t > 200)
                listo := this.Paso(Min(50, ah - t)), t := ah
            if listo
                try DllCall("dwmapi\DwmFlush")
            if (this.Ms() - ah < 4)                         ; sin composición de Windows no espera: se espera acá
                DllCall("Sleep", "uint", 7)
            Sleep(-1)                                       ; atiende la rueda, el mouse y el dibujo
        }
        this.meta.Clear(), this.anda := false, this.propio := true, App.Refresca(), this.propio := false
        if !this.fLibera
            this.fLibera := ObjBindMethod(this, "Libera")
        SetTimer(this.fLibera, -5000)                       ; cinco segundos sin deslizar: se tira la tira
    }
    static Paso(dt) {                                       ; devuelve si ya quedó en pantalla
        Critical
        cual := ""
        for k in this.meta.Clone() {
            if (!App.lim.Has(k) || App.scr.Get(k, 0) != this.puesto[k]) {      ; cambió de página, o se movió la barra con el mouse
                this.meta.Delete(k)
                continue
            }
            f := this.meta[k] - this.pos[k], mn := 1 / Gfx.esc, s := Max(mn, Abs(f) * (1 - Exp(-dt / 60)))      ; nunca menos de un píxel: así no se arrastra al llegar
            this.pos[k] := Abs(f) <= s ? this.meta[k] : this.pos[k] + (f > 0 ? s : -s)
            App.scr[k] := this.puesto[k] := Round(this.pos[k] * Gfx.esc) / Gfx.esc       ; en píxeles enteros, para que el texto no tiemble
            if (this.pos[k] = this.meta[k])
                this.meta.Delete(k)
            cual := k
        }
        r := cual = "" || this.meta.Count < 2 && this.Muestra(cual)
        if !r
            this.propio := true, App.Refresca(), this.propio := false
        Critical("Off")
        return r
    }
    ; ── Ajustes: la página se dibuja entera una vez, y al moverla solo se copia el pedazo que se ve ──
    static Vence() {                                        ; algo cambió: la próxima vez se vuelve a dibujar
        if this.propio
            return
        if (this.tira && App.vista != "ajus")
            this.Suelta(), SetTimer(ObjBindMethod(Gfx, "Recorta"), -1000)
        if this.tira
            this.tira.ok := false
        if (App.vista = "ajus" && this.tira) {              ; solo si se está usando: entrar a Ajustes no la arma
            if !this.fPre
                this.fPre := ObjBindMethod(this, "Antes")
            SetTimer(this.fPre, -150)
        }
    }
    ; la tira ocupa varios MB: si no se desliza por un rato, se tira y se devuelve la memoria
    static fLibera := 0
    static Libera() {
        if (this.anda || App.arrastre || !this.tira)
            return
        this.Suelta(), Gfx.Recorta()
    }
    static Antes() {                                        ; la prepara apenas hay un momento libre
        if (App.vista != "ajus" || App.arrastre)
            return
        if (App.sucio != "" || App.pintando)
            SetTimer(this.fPre, -150)
        else if this.Puede("ajus")
            this.Prepara()
    }
    static Puede(k) => k = "ajus" && App.vista = "ajus" && !App.pintando && !App.pop && !(App.HasOwnProp("dlg") && App.dlg) && App.avisoT = ""
        && Tema.material != "HyperGlass" && Gfx.g && App.escUsada = Gfx.esc && App.lim.Has(k) && App.lim[k].max > 0
    static Suelta() {
        if (t := this.tira)
            this.tira := 0, DllCall("gdiplus\GdipDeleteGraphics", "ptr", t.g), DllCall("gdiplus\GdipDisposeImage", "ptr", t.bmp), DllCall("SelectObject", "ptr", t.hdc, "ptr", t.viejo), DllCall("DeleteObject", "ptr", t.hbm), DllCall("DeleteDC", "ptr", t.hdc)
    }
    static Prepara() {
        Critical
        L := App.lim["ajus"], e := Gfx.esc, w := Gfx.w, alto := Gfx.h + Ceil(L.max * e) + 1
        if ((t := this.tira) && t.ok && t.w = w && t.esc = e && t.y = L.y && t.max = L.max && t.x = L.x)
            return true
        if (w * alto > 30000000 || App.pintando)
            return false
        P := ["g", "hdc", "hbm", "viejo", "bmp", "w", "h"], g0 := {}, t := this.tira
        for n in P
            g0.%n% := Gfx.%n%
        if (t && (t.w != w || t.h != alto || t.esc != e))
            this.Suelta(), t := 0
        l0 := App.lim, s0 := App.scr["ajus"], so := App.sobre, an := App.anim, sg := App.sigue, h0 := App.hitsN, c0 := App.clips, z0 := App.HasOwnProp("zona") ? App.zona : 0, l1 := App.lim.Clone(), ap := App.HasOwnProp("pildora") ? [App.altoPrev, App.pildora] : 0
        l1["ajus"] := {x: L.x, y: L.y, w: L.w, h: L.h, max: 0}
        App.pintando := true                                ; un dibujo que llegue mientras tanto espera su turno
        try {
            if t {
                for n in P
                    Gfx.%n% := t.%n%
            } else
                Gfx.g := 0, Gfx.Lienzo(w, alto)
            App.lim := l1, App.scr["ajus"] := 0, App.sobre := "", App.anim := Map()
            App.Pinta(w / e, alto / e, [L.x, L.y, L.w, alto / e - L.y])
            DllCall("gdiplus\GdipFlush", "ptr", Gfx.g, "int", 1), DllCall("GdiFlush")
            t := {ok: true, esc: e, x: L.x, y: L.y, max: L.max}
            for n in P
                t.%n% := Gfx.%n%
            this.tira := t
        } finally {
            for n in P
                Gfx.%n% := g0.%n%
            App.lim := l0, App.scr["ajus"] := s0, App.sobre := so, App.anim := an, App.sigue := sg, App.hitsN := h0, App.clips := c0, App.zona := z0, App.pintando := false
            if ap
                App.altoPrev := ap[1], App.pildora := ap[2]
            if App.repinta                                  ; llegó un pedido de dibujo mientras tanto
                App.repinta := false, this.propio := true, App.Refresca(), this.propio := false
        }
        return true
    }
    static Muestra(k) {                                     ; copia a la ventana el pedazo que corresponde
        if (!this.Puede(k) || App.sucio != "" || !this.Prepara())
            return false
        Critical
        t := this.tira, L := App.lim[k], e := Gfx.esc, sc := Round(App.scr[k] * e)
        x := Ceil((L.x + 12) * e), y := Round(L.y * e), w := Round((L.x + L.w) * e) - x, h := Round((L.y + L.h) * e) - y
        DllCall("gdiplus\GdipFlush", "ptr", Gfx.g, "int", 1)
        DllCall("BitBlt", "ptr", Gfx.hdc, "int", x, "int", y, "int", w, "int", h, "ptr", t.hdc, "int", x, "int", y + sc, "uint", 0xCC0020)
        DllCall("GdiFlush")
        al := Max(24, L.h * L.h / (L.h + L.max)), an := App.presion = "barra." k || App.sobre = "barra." k ? 6 : 3
        Gfx.Caja(L.x + L.w - 4 - an, L.y + 3 + (L.h - 6 - al) * App.scr[k] / L.max, an, al, an / 2, Tema.P.texto3)
        DllCall("gdiplus\GdipFlush", "ptr", Gfx.g, "int", 1), DllCall("GdiFlush")
        this.Botones(L, App.scr[k])
        dc := DllCall("GetDC", "ptr", App.hwnd, "ptr"), de := Tema.falso ? Papel.Junta(x, y, w, h) : Gfx.hdc
        DllCall("BitBlt", "ptr", dc, "int", x, "int", y, "int", w, "int", h, "ptr", de, "int", x, "int", y, "uint", 0xCC0020)
        DllCall("ReleaseDC", "ptr", App.hwnd, "ptr", dc)
        if !this.fLibera                                    ; también al arrastrar la barra: si después no se usa, se tira
            this.fLibera := ObjBindMethod(this, "Libera")
        SetTimer(this.fLibera, -5000)
        return true
    }
    static Botones(L, s) {                                  ; los botones se corren junto con el dibujo
        d := s - (L.HasOwnProp("va") ? L.va : L.s0), L.va := s
        if !d
            return
        q := []
        for z in App.hits {
            if (z.x >= L.x + 18 && z.x + z.w <= L.x + L.w - 14 && z.y >= L.y && z.y < L.y + L.h) {
                b := Min(L.y + L.h, z.y + z.h - d), z.y := Max(L.y, z.y - d), z.h := b - z.y
                if (z.h <= 0) {
                    App.rects.Delete(z.id)
                    continue
                }
                App.rects[z.id] := [z.x, z.y, z.w, z.h]
            }
            q.Push(z)
        }
        App.hits := q
    }
}
; ══════════════════════════ IDIOMA DE LA INTERFAZ ════════════════════════
; Los textos se escriben en español en todo el programa y se traducen al dibujarlos.
; Lo que escribe la persona (documentos, nombres de archivo, búsquedas) nunca pasa por acá.
class Lengua {
    static lang := "es", en := Map(), pat := [], falta := 0
    static nombres := ["Español", "English"], codigos := ["es", "en"]
    static Sistema() {                                      ; español si Windows está en español; si no, inglés
        id := 0
        try id := DllCall("GetUserDefaultUILanguage", "ushort")
        return (id & 0x3FF) = 0x0A ? "es" : "en"
    }
    static Pon(c) {
        this.lang := c = "en" ? "en" : "es", this.ya.Clear()
        if (this.lang = "en" && !this.en.Count)            ; la lista se carga recién cuando hace falta
            LenguaEn.Carga()
    }
    static ya := Map()                                      ; lo que ya se tradujo con un patrón, o que no tiene traducción
    static Tr(s) {
        if (this.lang = "es" || !(s is String) || s = "")
            return s
        if this.en.Has(s)
            return this.en[s]
        if this.ya.Has(s)
            return this.ya[s]
        r := s
        if RegExMatch(s, "[A-Za-zÁÉÍÓÚáéíóúñÑ]")             ; los números solos no se traducen
            for p in this.pat                               ; textos armados con datos: «Lín 3, Col 5», «¿Reemplazar «nota.txt»?»
                if RegExMatch(s, p[1], &m) {
                    r := p[2] is String ? RegExReplace(s, p[1], p[2]) : p[2](m)
                    break
                }
        if (r == s && this.falta && RegExMatch(s, "[a-zA-ZáéíóúñÁÉÍÓÚÑ]{3}"))   ; solo para las pruebas: anota lo que falta traducir
            this.falta[s] := 1
        if (this.ya.Count > 3000)
            this.ya.Clear()
        return this.ya[s] := r
    }
    static Lineas(s) {                                      ; un texto de varios renglones: cada uno por separado
        if (this.lang = "es" || !InStr(s, "`n"))
            return this.Tr(s)
        r := ""
        loop parse s, "`n"
            r .= (A_Index = 1 ? "" : "`n") this.Tr(A_LoopField)
        return r
    }
}
Tr(s) => Lengua.Tr(s)

; ══════════════════════════ TRADUCCIONES AL INGLÉS ════════════════════════
; Se genera con act/hace_en.py a partir de act/en_comun.py y en.py: no editar a mano.
class LenguaEn {
    static Carga() {
        m := Lengua.en, p := Lengua.pat
        m["Sistema"] := "System"
        m["Oscuro"] := "Dark"
        m["Claro"] := "Light"
        m["Acrílico"] := "Acrylic"
        m["Sólido"] := "Solid"
        m["Predeterminado"] := "Default"
        m["Grafito"] := "Graphite"
        m["Más transparente"] := "More transparent"
        m["Más opaco"] := "More opaque"
        m["Nítido"] := "Sharp"
        m["Suave"] := "Smooth"
        m["Automático"] := "Automatic"
        m["Fondo de pantalla"] := "Wallpaper"
        m["Celeste"] := "Sky blue"
        m["Menta"] := "Mint"
        m["Violeta"] := "Violet"
        m["Rosa"] := "Pink"
        m["Naranja"] := "Orange"
        m["Rojo"] := "Red"
        m["Amarillo"] := "Yellow"
        m["Sistema (el de Windows)"] := "System (the Windows one)"
        m["Ajustes"] := "Settings"
        m["Actualizaciones"] := "Updates"
        m["Apariencia"] := "Appearance"
        m["Idioma"] := "Language"
        m["Idioma de los menús y botones"] := "Language of menus and buttons"
        m["Buscar actualizaciones automáticamente"] := "Check for updates automatically"
        m["Material de la ventana"] := "Window material"
        m["Origen del efecto"] := "Effect source"
        m["Todos los materiales, menos Sólido, muestran tu fondo desenfocado"] := "All materials except Solid show your blurred wallpaper"
        m["Automático elige lo mejor para cada material"] := "Automatic chooses the best for each material"
        m["Tono liso, sin transparencia"] := "Plain color, no transparency"
        m["Tono liso: tu Windows no está mostrando la transparencia"] := "Plain color: your Windows is not showing transparency"
        m["Dibujado por el programa con tu fondo de pantalla"] := "Drawn by the app using your wallpaper"
        m["Dibujado por Windows"] := "Drawn by Windows"
        m["Color de fondo"] := "Background color"
        m["El de cada material, o el gris azulado del tema graphite de rustyfiles"] := "Each material's own, or the bluish gray of rustyfiles' graphite theme"
        m["Se nota en el tema oscuro y con el fondo liso"] := "Noticeable in the dark theme with a plain background"
        m["Transparencia"] := "Transparency"
        m["Con este material no cambia nada: el fondo es liso"] := "With this material it changes nothing: the background is plain"
        m["Cuánto se ve lo que hay detrás"] := "How much of what is behind shows through"
        m["Tema"] := "Theme"
        m["Oscuro, claro o el que use Windows"] := "Dark, light or whatever Windows uses"
        m["Color de acento"] := "Accent color"
        m["Tamaño de la interfaz"] := "Interface size"
        m["Agranda o achica menús y botones"] := "Makes menus and buttons bigger or smaller"
        m["Letra de los menús"] := "Menu font"
        m["Nítido usa el ClearType de Windows cuando el fondo es liso"] := "Sharp uses Windows ClearType when the background is plain"
        m["Animaciones"] := "Animations"
        m["Al minimizar, maximizar y pasar el mouse"] := "When minimizing, maximizing and hovering"
        m["Hecho por EsqueletonBX con AutoHotkey 2.0.35. No necesitás instalar AutoHotkey para usarlo."] := "Made by EsqueletonBX with AutoHotkey 2.0.35. You don't need to install AutoHotkey to use it."
        m["Abrir Configuración"] := "Open Settings"
        m["No se pudo abrir Configuración"] := "Couldn't open Settings"
        m["Te lleva a Configuración. Windows pide que lo elijas vos"] := "Takes you to Windows Settings. Windows asks you to choose it yourself"
        m["Siempre visible"] := "Always on top"
        m["Siempre visible: activado"] := "Always on top: on"
        m["Siempre visible: desactivado"] := "Always on top: off"
        m["Aceptar"] := "OK"
        m["Cancelar"] := "Cancel"
        m["Cerrar"] := "Close"
        m["Guardar"] := "Save"
        m["Minimizar"] := "Minimize"
        m["Maximizar"] := "Maximize"
        m["Restaurar"] := "Restore"
        m["Primero respondé la pregunta que está abierta"] := "First answer the open question"
        m["Cada vez que lo abro"] := "Every time I open it"
        m["Cada hora"] := "Every hour"
        m["Una vez por día"] := "Once a day"
        m["Una vez por semana"] := "Once a week"
        m["Nunca"] := "Never"
        m["Está apagado: podés buscarlas con el botón de arriba"] := "It's off: you can check with the button above"
        m["Sin enviar datos tuyos. Solo avisa: vos elegís cuándo instalar"] := "Sends none of your data. It only lets you know: you choose when to install"
        m["No se pudo conectar. Revisá internet"] := "Couldn't connect. Check your internet"
        m["GitHub no trajo los datos esperados"] := "GitHub didn't return the expected data"
        m["Tardó demasiado. Probá de nuevo más tarde"] := "It took too long. Try again later"
        m["Todavía no hay versiones publicadas"] := "No versions published yet"
        m["No se pudo descargar. Revisá internet"] := "Couldn't download. Check your internet"
        m["La descarga llegó incompleta. Probá de nuevo más tarde"] := "The download was incomplete. Try again later"
        m["Windows no dejó abrir el instalador"] := "Windows didn't allow opening the installer"
        m["Tenés la última versión"] := "You have the latest version"
        m["Tarda unos segundos y se vuelve a abrir sola"] := "It takes a few seconds and reopens by itself"
        m["Cuando termine, se cierra y se vuelve a abrir ya actualizado"] := "When it's done, it closes and reopens already updated"
        m["Todavía no se buscaron actualizaciones"] := "Updates haven't been checked yet"
        m["Descargando…"] := "Downloading…"
        m["Actualizar"] := "Update"
        m["Buscando…"] := "Checking…"
        m["Actualizar ahora"] := "Update now"
        m["Buscar actualizaciones"] := "Check for updates"
        m["Vidrio en vivo: se ve lo que hay detrás de la ventana"] := "Live glass: shows what is behind the window"
        m["Ver lo que hay detrás"] := "Show what is behind"
        m["Tu Windows no lo permite: se ve el fondo de pantalla"] := "Your Windows doesn't allow it: the wallpaper is shown"
        m["En vivo: íconos y ventanas de atrás"] := "Live: icons and windows behind"
        m["Solo el fondo de pantalla. La ventana sale en las capturas"] := "Only the wallpaper. The window appears in screenshots"
        m["Escarcha"] := "Frost"
        m["Cuánto se desenfoca lo que hay detrás"] := "How much what is behind is blurred"
        m["Tinte"] := "Tint"
        m["Oscurece o aclara el vidrio para que se lea bien"] := "Darkens or lightens the glass so text is easy to read"
        m["Refracción de bordes"] := "Edge refraction"
        m["Los bordes curvan lo de atrás, como un vidrio grueso"] := "The edges bend what is behind, like thick glass"
        m["Saturación de color"] := "Color saturation"
        m["Colores más apagados o más vivos"] := "Duller or more vivid colors"
        m["Capa de superficie"] := "Surface layer"
        m["Un velo claro y parejo por encima del vidrio"] := "An even, light veil over the glass"
        m["Sin refracción si está maximizada"] := "No refraction when maximized"
        m["Desactiva la refracción de bordes en las ventanas maximizadas"] := "Turns off edge refraction on maximized windows"
        m["Congelar el vidrio cuando no esté al frente"] := "Freeze the glass when not in front"
        m["Se actualiza solo mientras la ventana está adelante. Gasta menos"] := "Updates only while the window is in front. Uses less power"
        m["Configuración de HyperGlass"] := "HyperGlass settings"
        m["Los cambios se ven al instante"] := "Changes show instantly"
        m["Restablecer valores"] := "Reset to defaults"
        m["Cuánto se desenfoca. En 0 es transparente"] := "How much it blurs. At 0 it is clear"
        m["Cuánto tono del tema va encima del vidrio"] := "How much theme tone goes over the glass"
        m["Cuánto desvían los bordes lo de atrás"] := "How much the edges bend what is behind"
        m["Qué tan intensos se ven los colores"] := "How intense the colors look"
        m["Cuánto cubren el vidrio los fondos. Muy baja, cuesta leer"] := "How much the surfaces cover the glass. Too low is hard to read"
        m["Guarda la última imagen y gasta menos"] := "Keeps the last image and uses less power"
        m["Actualizar el vidrio al arrastrar"] := "Update the glass while dragging"
        m["Copia lo de atrás en cada movimiento. Puede quedar atrasado"] := "Copies what is behind on every move. It may lag behind"
        m["Mientras arrastrás, el fondo queda quieto y se actualiza al soltar"] := "While dragging, the background stays still and updates on release"
        m["Motor del vidrio"] := "Glass engine"
        m["Propio"] := "Own"
        m["Windows: fluido al arrastrar, con menos ajustes"] := "Windows: smooth when dragging, fewer settings"
        m["Windows no muestra transparencias: se usa el propio"] := "Windows isn't showing transparency: the app's own glass is used"
        m["Propio: todos los ajustes, quieto al arrastrar"] := "Own: all settings, still while dragging"
        m["Los efectos de transparencia de Windows están apagados: se usa el propio"] := "Windows transparency effects are off: the app's own glass is used"
        m["El origen del efecto no está en Automático: se usa el propio"] := "The effect source isn't Automatic: the app's own glass is used"
        m["Gris acrílico liso, igual que en rustyfiles"] := "Plain acrylic gray, same as rustyfiles"
        m["Reloj"] := "Clock"
        m["Abrir Reloj"] := "Open Clock"
        m["Salir"] := "Exit"
        m["a. m."] := "AM"
        m["p. m."] := "PM"
        m["Alarmas"] := "Alarms"
        m["Temporizador"] := "Timer"
        m["Cronómetro"] := "Stopwatch"
        m["Reloj mundial"] := "World clock"
        m["Enfoque"] := "Focus"
        m["Ajustes (Ctrl+,)"] := "Settings (Ctrl+,)"
        m["Alarma"] := "Alarm"
        m["Agregar alarma"] := "Add alarm"
        m["Nueva alarma"] := "New alarm"
        m["Cambiar la alarma"] := "Edit alarm"
        m["Apagada"] := "Off"
        m["No hay ninguna alarma prendida"] := "No alarm is on"
        m["Todavía no hay alarmas"] := "No alarms yet"
        m["Tocá «Agregar alarma» para crear la primera."] := "Click “Add alarm” to create your first one."
        m["Próxima alarma:"] := "Next alarm:"
        m["hoy"] := "today"
        m["mañana"] := "tomorrow"
        m["Suena en menos de 1 min"] := "Rings in less than 1 min"
        m["Solo una vez"] := "Only once"
        m["Todos los días"] := "Every day"
        m["Lunes a viernes"] := "Weekdays"
        m["Fines de semana"] := "Weekends"
        m["Pospuesta hasta las"] := "Snoozed until"
        m["Cambiar"] := "Edit"
        m["Apagar"] := "Turn off"
        m["Prender"] := "Turn on"
        m["Duplicar"] := "Duplicate"
        m["Borrar"] := "Delete"
        m["¿Borrar esta alarma?"] := "Delete this alarm?"
        m["Nombre"] := "Name"
        m["Por ejemplo: Despertarse"] := "For example: Wake up"
        m["Se repite"] := "Repeats"
        m["Sonido"] := "Sound"
        m["Posponer"] := "Snooze"
        m["No posponer"] := "Don't snooze"
        m["5 minutos"] := "5 minutes"
        m["10 minutos"] := "10 minutes"
        m["15 minutos"] := "15 minutes"
        m["20 minutos"] := "20 minutes"
        m["30 minutos"] := "30 minutes"
        m["Elegir un archivo .wav…"] := "Choose a .wav file…"
        m["Elegí un sonido"] := "Choose a sound"
        m["Sonidos (*.wav)"] := "Sounds (*.wav)"
        m["Pitido de Windows"] := "Windows beep"
        m["No sonaron algunas alarmas"] := "Some alarms didn't ring"
        m["Agregar temporizador"] := "Add timer"
        m["Nuevo temporizador"] := "New timer"
        m["Cambiar el temporizador"] := "Edit timer"
        m["horas"] := "hours"
        m["minutos"] := "minutes"
        m["segundos"] := "seconds"
        m["Por ejemplo: Fideos"] := "For example: Pasta"
        m["Siguen contando aunque cierres la ventana"] := "They keep counting even if you close the window"
        m["1 temporizador en marcha"] := "1 timer running"
        m["Todavía no hay temporizadores"] := "No timers yet"
        m["Tocá «Agregar temporizador» para crear uno."] := "Click “Add timer” to create one."
        m["Mostrar en una ventanita"] := "Show in a mini window"
        m["Reiniciar"] := "Reset"
        m["Elegí cuánto tiempo tiene que contar"] := "Choose how long it should count"
        m["Vuelta"] := "Lap"
        m["Tiempo de vuelta"] := "Lap time"
        m["la más rápida"] := "fastest"
        m["la más lenta"] := "slowest"
        m["Tocá la bandera para marcar una vuelta"] := "Click the flag to mark a lap"
        m["Espacio para empezar · V para marcar una vuelta · R para reiniciar"] := "Space to start · L to mark a lap · R to reset"
        m["Empezar o pausar (Espacio)"] := "Start or pause (Space)"
        m["Vuelta (V)"] := "Lap (L)"
        m["Reiniciar (R)"] := "Reset (R)"
        m["La hora de esta PC"] := "This PC's time"
        m["Otras ciudades"] := "Other cities"
        m["Agregar ciudad"] := "Add city"
        m["Buscar una ciudad"] := "Search for a city"
        m["Agregá ciudades para ver qué hora es en otros lugares del mundo."] := "Add cities to see what time it is elsewhere in the world."
        m["No hay ninguna ciudad con ese nombre en la lista"] := "There is no city with that name on the list"
        m["No se encontró su zona horaria en Windows"] := "Its time zone was not found in Windows"
        m["Hoy"] := "Today"
        m["Mañana"] := "Tomorrow"
        m["Ayer"] := "Yesterday"
        m["misma hora"] := "same time"
        m["más"] := "ahead"
        m["menos"] := "behind"
        m["Quitar"] := "Remove"
        m["Santiago de Chile"] := "Santiago"
        m["Río de Janeiro"] := "Rio de Janeiro"
        m["Panamá"] := "Panama City"
        m["La Habana"] := "Havana"
        m["Ciudad de México"] := "Mexico City"
        m["San José de Costa Rica"] := "San José"
        m["Nueva York"] := "New York"
        m["Los Ángeles"] := "Los Angeles"
        m["Reikiavik"] := "Reykjavik"
        m["Londres"] := "London"
        m["Dublín"] := "Dublin"
        m["Lisboa"] := "Lisbon"
        m["París"] := "Paris"
        m["Bruselas"] := "Brussels"
        m["Ámsterdam"] := "Amsterdam"
        m["Berlín"] := "Berlin"
        m["Roma"] := "Rome"
        m["Zúrich"] := "Zurich"
        m["Viena"] := "Vienna"
        m["Estocolmo"] := "Stockholm"
        m["Varsovia"] := "Warsaw"
        m["Praga"] := "Prague"
        m["Atenas"] := "Athens"
        m["Bucarest"] := "Bucharest"
        m["Kiev"] := "Kyiv"
        m["Estambul"] := "Istanbul"
        m["Moscú"] := "Moscow"
        m["El Cairo"] := "Cairo"
        m["Johannesburgo"] := "Johannesburg"
        m["Riad"] := "Riyadh"
        m["Dubái"] := "Dubai"
        m["Teherán"] := "Tehran"
        m["Nueva Delhi"] := "New Delhi"
        m["Bombay"] := "Mumbai"
        m["Daca"] := "Dhaka"
        m["Yakarta"] := "Jakarta"
        m["Singapur"] := "Singapore"
        m["Pekín"] := "Beijing"
        m["Shanghái"] := "Shanghai"
        m["Taipéi"] := "Taipei"
        m["Seúl"] := "Seoul"
        m["Tokio"] := "Tokyo"
        m["Sídney"] := "Sydney"
        m["Foco"] := "Focus"
        m["Descanso corto"] := "Short break"
        m["Descanso largo"] := "Long break"
        m["Bloque"] := "Block"
        m["de"] := "of"
        m["Hoy:"] := "Today:"
        m["bloque de foco"] := "focus block"
        m["bloques de foco"] := "focus blocks"
        m["Cuánto dura cada parte"] := "How long each part lasts"
        m["Tiempo de trabajo o estudio"] := "Time to work or study"
        m["Entre un bloque y otro"] := "Between one block and the next"
        m["Cada tantos bloques de foco"] := "Every few focus blocks"
        m["Descanso largo cada"] := "Long break every"
        m["Cantidad de bloques de foco"] := "Number of focus blocks"
        m["Seguir solo"] := "Keep going"
        m["Sin esperar a que toques empezar"] := "Without waiting for you to press start"
        m["Pasar al siguiente bloque"] := "Skip to the next block"
        m["Empezar de nuevo"] := "Start over"
        m["Terminó el bloque de foco: hora de descansar"] := "Focus block done: time for a break"
        m["Terminó el descanso: a seguir"] := "Break over: back to it"
        m["Detener"] := "Stop"
        m["Un minuto más"] := "One more minute"
        m["Terminó el temporizador"] := "Timer finished"
        m["Sonó tarde porque la PC estaba suspendida"] := "It rang late because the PC was asleep"
        m["Enter: detener · Espacio: posponer"] := "Enter: stop · Space: snooze"
        m["Enter: detener · Espacio: un minuto más"] := "Enter: stop · Space: one more minute"
        m["Nadie la apagó: se pospuso sola"] := "Nobody turned it off: it snoozed by itself"
        m["Las alarmas y los temporizadores siguen funcionando. Para abrirlo, tocá el reloj junto a la hora."] := "Alarms and timers keep working. To open it, click the clock next to the time."
        m["Despierta la PC un minuto antes de una alarma o un temporizador de Reloj Moderno."] := "Wakes the PC a minute before a Reloj Moderno alarm or timer."
        m["Reloj "] := "Clock "
        m["Formato de 24 horas"] := "24-hour format"
        m["Por ejemplo, 18:30"] := "For example, 18:30"
        m["Por ejemplo, 6:30 p. m."] := "For example, 6:30 PM"
        m["Para las alarmas nuevas, los temporizadores y el enfoque"] := "For new alarms, timers and focus"
        m["Cuánto tiempo suena"] := "How long it rings"
        m["Si nadie la apaga, después de eso se calla sola"] := "If nobody turns it off, it goes quiet after that"
        m["1 minuto"] := "1 minute"
        m["3 minutos"] := "3 minutes"
        m["Funcionamiento"] := "How it runs"
        m["Ícono junto a la hora"] := "Icon next to the time"
        m["Al cerrar la ventana, el Reloj sigue funcionando ahí"] := "When you close the window, the Clock keeps running there"
        m["Al cerrar la ventana, el Reloj se cierra y no suena nada"] := "When you close the window, the Clock exits and nothing rings"
        m["Iniciar con Windows"] := "Start with Windows"
        m["Para que todo suene desde que prendés la PC, sin abrir el Reloj"] := "So everything rings from the moment you turn on the PC, without opening the Clock"
        m["Despertar la PC para que suene"] := "Wake the PC so it rings"
        m["Si está suspendida, Windows la despierta un minuto antes"] := "If it is asleep, Windows wakes it a minute before"
        m["Atajos de teclado"] := "Keyboard shortcuts"
        m["Funcionan desde cualquier programa, aunque el Reloj esté escondido."] := "They work from any program, even when the Clock is hidden."
        m["Abrir o esconder el Reloj"] := "Open or hide the Clock"
        m["Tocá el botón y apretá las teclas que quieras"] := "Click the button and press the keys you want"
        m["Empezar o pausar"] := "Start or pause"
        m["Lo de la ventanita o, si no hay ninguna, el cronómetro"] := "What's in the mini window or, if there is none, the stopwatch"
        m["Apretá las teclas…"] := "Press the keys…"
        m["Elegir atajo"] := "Choose shortcut"
        m["Usá Ctrl, Alt o Windows junto con otra tecla"] := "Use Ctrl, Alt or Windows together with another key"
        m["Ese atajo ya lo usa la otra acción"] := "The other action already uses that shortcut"
        m["en marcha"] := "running"
        m["en pausa"] := "paused"
        m["Pantalla completa"] := "Full screen"
        m["Reloj en pantalla completa"] := "Full-screen clock"
        m["Reloj en pantalla completa (F11)"] := "Full-screen clock (F11)"
        m["Para dejar la PC como reloj de mesa de luz. Esc para salir"] := "To use the PC as a bedside clock. Esc to exit"
        m["Mostrar (F11)"] := "Show (F11)"
        m["Que la pantalla no se apague"] := "Keep the screen on"
        m["Mientras el reloj está en pantalla completa"] := "While the clock is in full screen"
        m["Esc para salir · T para atenuar"] := "Esc to exit · T to dim"
        m["Más"] := "More"
        m["Cerrar Reloj Moderno"] := "Close Reloj Moderno"
        m["Nada va a sonar hasta que lo abras otra vez"] := "Nothing will ring until you open it again"
        p.Push(["^Listo: (.+)$", "Done: $1"])
        p.Push(["^Windows no dejó usar el atajo (.+)$", "Windows didn't allow the shortcut $1"])
        p.Push(["^Suena en (.+)$", "Rings in $1"])
        p.Push(["^(\d+) temporizadores en marcha$", "$1 timers running"])
        p.Push(["^(\d+) minutos$", "$1 minutes"])
        p.Push(["^(\d+) bloques$", "$1 blocks"])
        p.Push(["^Posponer (\d+) min$", "Snooze $1 min"])
        p.Push(["^Pospuesta (\d+) minutos$", "Snoozed for $1 minutes"])
        p.Push(["^Sonó (\d+) minutos y se apagó sola$", "It rang for $1 minutes and stopped by itself"])
        p.Push(["^Se borró el temporizador «(.*)»$", "Deleted the timer “$1”"])
        p.Push(["^La PC estaba apagada o suspendida a la hora de: (.+)\.$", "The PC was off or asleep at: $1."])
        p.Push(["^Windows no tiene la zona horaria de (.+)$", "Windows doesn't have the time zone for $1"])
        p.Push(["^Windows no dejó programarlo: (.+)$", "Windows didn't allow it: $1"])
        p.Push(["^Alarma (\d+)$", "Alarm $1"])
        p.Push(["^Timbre (\d+)$", "Ring $1"])
        p.Push(["^Se aplican al instante y quedan guardados\.  ·  Versión (.+)$", "They apply instantly and are saved.  ·  Version $1"])
        p.Push(["^Acrílico de Windows (\d+) \(compilación (\d+)\)$", "Windows $1 acrylic (build $2)"])
        p.Push(["^Esta versión de Windows \(compilación (\d+)\) no lo tiene: se usa el propio$", "This Windows version (build $1) doesn't have it: the app's own glass is used"])
        p.Push(["^Listo: se actualizó a la versión (.+)$", "Done: updated to version $1"])
        p.Push(["^GitHub no respondió bien \((.+)\)\. Probá más tarde$", "GitHub didn't respond properly ($1). Try again later"])
        p.Push(["^Hay una versión nueva, la (.+)\. Tocá el botón de arriba para actualizar$", "Version $1 is out. Click the button at the top to update"])
        p.Push(["^Versión (.+) disponible$", "Version $1 available"])
        p.Push(["^Versión (.+)$", "Version $1"])
        p.Push(["^Última búsqueda: (.+)$", "Last check: $1"])
        p.Push(["^Actualizar a la (.+)$", "Update to $1"])
        p.Push(["^Algo falló y quedó anotado: (.*)$", "Something went wrong and was logged: $1"])
        p.Push(["^Los cambios se aplican al instante y quedan guardados\.  ·  Versión (.+)$", "Changes apply instantly and are saved.  ·  Version $1"])
        p.Push(["^(\d+) %$", "$1 %"])
    }
}
; ══════════════════════════ APLICACIÓN ════════════════════════════════
class App {
    static nombre := "Reloj", version := "1.0.0", dir := A_AppData "\RelojModerno", interno := "RelojModerno·Principal"
    static vista := "edit", eds := Map(), foco := "", hits := [], hitsN := [], clips := [], sobre := "", presion := ""
    static anim := Map(), scr := Map(), lim := Map(), limV := Map(), pop := 0, dlg := 0, avisoT := "", parpadeo := true, fijada := false
    static activa := true, arrastre := 0, tPrev := 0, cursorI := false, hwnd := 0, maxi := false, mx := 0, my := 0, dt := 16
    static sigue := false, animando := false, escUsada := 0, pintando := false, repinta := false, sucio := "todo", previo := "", rects := Map(), zona := 0
    static animV := true, escala := 100, dpi := 96, listo := false, visible := false
    ; ajustes
    static idioma := "", inicio := true, bandeja := true, despertar := true, h24 := true, seguir := true
    static sonidoDef := "Alarma 1", sonar := 5, winX := "", winY := "", avisado := false, pantallaOn := true
    static atajoAbre := "", atajoPlay := "", captura := "", grande := false, tenue := false, rectG := 0
    ; datos
    static sec := "alarmas", alas := [], temps := [], ciudades := [], sigId := 1
    static cro := {corre: false, acum: 0, t0: 0, vueltas: []}
    static enf := {foco: 25, corto: 5, largo: 15, cada: 4, fase: "foco", n: 1, corre: false, rest: 1500000, fin: 0}
    static hoy := {dia: "", n: 0, min: 0}
    ; lo que está pasando
    static edi := 0, sonando := 0, cola := [], vivos := [], picks := Map(), pickF := "", pickBuf := "", zonaAct := 0
    static ultMin := "", despT := "", despSucio := true, despMal := "", tipV := "", ventanaW := 780, ventanaH := 600
    static tarea := "Reloj Moderno - despertar"
    static Fallo(e, modo) {
        try FileAppend(A_Now "  " this.version "  " Type(e) ": " e.Message " | " e.Extra " | " e.What " L" e.Line "`n", this.dir "\errores.txt", "UTF-8")
        this.pintando := false, this.clips := []
        try SetTimer(() => this.Refresca(), -50)
        try this.Aviso("Algo falló y quedó anotado: " e.Message)
        return 1
    }

    ; ── Arranque ───────────────────────────────────────────────────────
    static Start() {
        try DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
        fondo := false
        for a in A_Args
            fondo := fondo || a = "/fondo" || a = "/despierta"
        if this.PasaAOtra(fondo)
            ExitApp()
        WinSetTitle(this.interno, A_ScriptHwnd), OnMessage(0x4A, ObjBindMethod(this, "MCopia"))
        OnMessage(0x218, ObjBindMethod(this, "MEnergia"))
        OnError(ObjBindMethod(this, "Fallo")), this.Lee(), Gfx.Init()
        Gfx.fam["d"] := Gfx.Familia(["Segoe UI Variable Display Light", "Segoe UI Light", "Segoe UI Semilight", "Segoe UI", "Tahoma", "Arial"], &hay)
        this.gui := Gui("+Caption +MinimizeBox -DPIScale +0x02000000", Tr(this.nombre))
        this.gui.BackColor := "000000", this.hwnd := this.gui.Hwnd
        dpi := 0
        try dpi := DllCall("GetDpiForWindow", "ptr", this.hwnd, "uint")
        this.dpi := dpi ? dpi : A_ScreenDPI, Gfx.esc := this.dpi / 96 * this.escala / 100
        for par in [[0x0F, "MPinta"], [0x14, "MBorra"], [0x83, "MCalcula"], [0x84, "MZona"], [0x86, "MActivaNC"], [0x85, "MSinMarco"], [0xAE, "MSinMarco"], [0xAF, "MSinMarco"], [0x112, "MSistema"], [0x03, "MMovida"], [0x46, "MUbica"], [0x47, "MPosCambiada"], [0x05, "MTam"], [0x06, "MActiva"]
            , [0x200, "MMueve"], [0x2A3, "MSale"], [0x2A2, "MSale"], [0x201, "MBaja"], [0x203, "MBaja"], [0x202, "MSube"], [0x204, "MDer"], [0x20A, "MRueda"]
            , [0x100, "MTecla"], [0x104, "MTecla"], [0x102, "MLetra"], [0x20, "MCursor"], [0x0C, "MSinRepinte"], [0x80, "MSinRepinte"], [0x2E0, "MDpi"], [0x1A, "MCambio"], [0x215, "MSuelta"]]
            OnMessage(par[1], ObjBindMethod(this, par[2]), 3)
        this.Cubre(true)                                     ; antes del primer cálculo y del material
        this.gui.OnEvent("Close", (*) => (this.Cierra(), 1))
        OnExit(ObjBindMethod(this, "Sale"))
        for k in ["anom", "tnom", "cbus"]
            this.eds[k] := Ed()
        if fondo                                            ; arranca escondido (con Windows o tras instalar): el material se
            Tema.Arma(), this.temaPend := true              ; aplica al mostrarlo, como en Ejecutar Moderno
        else
            Tema.Aplica(this.hwnd)
        this.Icono()
        for k, m in Map("fCuadro", "Refresca", "fAnima", "Anima", "fAviso", "FinAviso", "fAyuda", "Ayuda", "fMuestra", "Muestra", "fTic", "Tic", "fCro", "CroPulso", "fPita", "Pita")
            this.%k% := ObjBindMethod(this, m)
        this.ArmaSonidos(), this.LeeDatos()
        this.gui.Show("Hide")
        DllCall("SetWindowPos", "ptr", this.hwnd, "ptr", 0, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x37)
        this.Ubica()
        this.listo := true, this.PonInicio(), this.PonBandeja(), this.PonAtajos()
        SetTimer(ObjBindMethod(this, "Late"), 530), SetTimer(this.fTic, 200)
        Actualiza.Ini("RelojModerno")
        if (Flota.que != "" && this.FlotaInfo())
            Flota.Abre(Flota.que)
        if !fondo
            this.Muestra()
        this.Tic(), this.CroTimer()
    }
    static PuedeCerrar() {
        if this.dlg
            this.Muestra(), this.Aviso("Primero respondé la pregunta que está abierta")
        return !this.dlg
    }
    static CierraYa() => ExitApp()
    static Sale(motivo := "", *) {
        try this.GuardaCfg()
        try this.GuardaDatos()
        try this.Sonido("")
        try this.BorraTarea()                               ; cerrado, ya no tiene sentido despertar la PC
    }
    static Salir(*) => ExitApp()
    ; si ya está abierto, lo muestra y esta copia se cierra
    static PasaAOtra(fondo) {
        DllCall("CreateMutexW", "ptr", 0, "int", 0, "wstr", "RelojModerno_Unico", "ptr")
        if (A_LastError != 183)
            return false
        if fondo                                            ; al iniciar Windows o al despertar la PC ya estaba abierto
            return true
        h := 0
        loop 50 {
            if (h := DllCall("FindWindowW", "wstr", "AutoHotkey", "wstr", this.interno, "ptr"))
                break
            Sleep(100)
        }
        if h {
            DllCall("GetWindowThreadProcessId", "ptr", h, "uint*", &pid := 0), DllCall("AllowSetForegroundWindow", "uint", pid)
            cd := Buffer(24, 0), NumPut("ptr", 0x52454C4A, cd), DllCall("SendMessageTimeoutW", "ptr", h, "uint", 0x4A, "ptr", 0, "ptr", cd, "uint", 2, "uint", 5000, "ptr*", 0)
        }
        return true
    }
    static MCopia(w, l, m, h) {
        if (NumGet(l, 0, "ptr") != 0x52454C4A || !this.listo)
            return
        SetTimer(this.fMuestra, -1)
        return 1
    }
    static MEnergia(w, *) {                                 ; volvió de la suspensión: revisa enseguida lo que tenía que sonar
        if (w = 7 || w = 18)
            SetTimer(this.fTic, -300), SetTimer(this.fTic, 200), this.despSucio := true
    }
    static Icono() {
        try {
            if A_IsCompiled {
                h1 := LoadPicture(A_ScriptFullPath, "Icon1 w32 h32", &t), h2 := LoadPicture(A_ScriptFullPath, "Icon1 w16 h16", &t)
                SendMessage(0x80, 1, h1, , this.hwnd), SendMessage(0x80, 0, h2, , this.hwnd)
            } else if FileExist(A_ScriptDir "\RelojModerno.ico") {
                TraySetIcon(A_ScriptDir "\RelojModerno.ico")
                SendMessage(0x80, 1, LoadPicture(A_ScriptDir "\RelojModerno.ico", "w32 h32", &t), , this.hwnd)
            }
        }
    }
    static Ent(v, d, a, b) => IsInteger(v) ? Max(a, Min(b, Integer(v))) : d

    ; ── Mostrar y ocultar ──────────────────────────────────────────────
    static Ubica() {                                        ; donde quedó la última vez, o en el medio de la pantalla
        w := Round(this.ventanaW * Gfx.esc), h := Round(this.ventanaH * Gfx.esc)
        if (this.winX != "" && this.winY != "")
            loop MonitorGetCount() {
                MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
                if (this.winX >= l - 40 && this.winX < r - 120 && this.winY >= t - 10 && this.winY < b - 60) {
                    DllCall("SetWindowPos", "ptr", this.hwnd, "ptr", 0, "int", this.winX, "int", this.winY, "int", w, "int", h, "uint", 0x14)
                    return
                }
            }
        MonitorGetWorkArea(MonitorGetPrimary(), &ml, &mt, &mr, &mb)
        try {
            CoordMode("Mouse", "Screen"), MouseGetPos(&px, &py)
            loop MonitorGetCount() {
                MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
                if (px >= l && px < r && py >= t && py < b)
                    ml := l, mt := t, mr := r, mb := b
            }
        }
        w := Min(w, mr - ml), h := Min(h, mb - mt)
        DllCall("SetWindowPos", "ptr", this.hwnd, "ptr", 0, "int", ml + (mr - ml - w) // 2, "int", mt + (mb - mt - h) // 2, "int", w, "int", h, "uint", 0x14)
    }
    static Muestra(arriba := false, *) {
        if !this.listo
            return
        if !this.visible
            SetTimer(() => Actualiza.AlVolver(), -800)
        if DllCall("IsIconic", "ptr", this.hwnd)
            DllCall("ShowWindow", "ptr", this.hwnd, "int", 9)
        if this.temaPend
            this.temaPend := false, Tema.Aplica(this.hwnd)
        if !this.visible {
            this.visible := true
            this.Presenta()
        } else
            this.Refresca()
        if (arriba = true)
            WinSetAlwaysOnTop(1, this.hwnd)
        if (this.idioma = "" && !this.dlg)                  ; la primera vez que se abre: que elija el idioma
            SetTimer(() => this.EligeIdioma(), -300)
        DllCall("SetForegroundWindow", "ptr", this.hwnd)
        if !WinActive("ahk_id " this.hwnd)
            try WinActivate("ahk_id " this.hwnd)
        this.CroTimer()
    }
    static Cubre(si) {                                       ; DWMWA_CLOAK
        try DllCall("dwmapi\DwmSetWindowAttribute", "ptr", this.hwnd, "uint", 13, "int*", si ? 1 : 0, "uint", 4)
    }
    static Oculta(*) {
        if this.grande
            this.PonGrande(false)
        this.pop := 0, this.Ayuda(0), this.GuardaPos(), this.Cubre(true), DllCall("ShowWindow", "ptr", this.hwnd, "int", 0), this.visible := false
        try this.GuardaCfg()
        this.CroTimer(), SetTimer(ObjBindMethod(Gfx, "Recorta"), -1500)
    }
    static GuardaPos() {
        if (this.grande || !this.visible || DllCall("IsIconic", "ptr", this.hwnd))
            return
        r := Buffer(16, 0), DllCall("GetWindowRect", "ptr", this.hwnd, "ptr", r), this.winX := NumGet(r, 0, "int"), this.winY := NumGet(r, 4, "int")
    }
    static Cierra(*) {                                      ; la X: queda junto a la hora, o se cierra del todo
        if this.sonando
            return
        if this.dlg
            return this.Muestra()
        if !this.bandeja
            return ExitApp()
        this.Oculta()
        if !this.avisado {
            this.avisado := true, this.GuardaCfg()
            try TrayTip(Tr("Las alarmas y los temporizadores siguen funcionando. Para abrirlo, tocá el reloj junto a la hora."), "Reloj Moderno", 0x24)
        }
    }
    static Clave => "HKCU\Software\Microsoft\Windows\CurrentVersion\Run"
    static PonInicio() {
        if !A_IsCompiled                                    ; solo la versión instalada se anota para arrancar con Windows
            return
        v := '"' A_ScriptFullPath '" /fondo', ya := RegRead(this.Clave, "RelojModerno", "")
        try {
            if (this.inicio && ya != v)
                RegWrite(v, "REG_SZ", this.Clave, "RelojModerno")
            else if (!this.inicio && ya != "")
                RegDelete(this.Clave, "RelojModerno")
        }
    }
    static EligeIdioma() {
        a := [["Español", () => this.PonIdioma(1)], ["English", () => this.PonIdioma(2)]]
        if (Lengua.Sistema() = "en")                        ; el de Windows va primero, resaltado
            a := [a[2], a[1]]
        this.Pregunta("Idioma · Language", "Elegí el idioma del programa. Lo podés cambiar en Ajustes.`nChoose the language for the app. You can change it in Settings.", a)
    }
    static PonIdioma(i) {
        this.idioma := Lengua.codigos[i], Lengua.Pon(this.idioma), this.GuardaCfg(), this.PonBandeja(), WinSetTitle(Tr(this.nombre), this.hwnd), this.Refresca()
        if Flota.que
            Flota.Pinta()
    }
    static PonBandeja() {
        A_TrayMenu.Delete()
        A_TrayMenu.Add(Tr("Abrir Reloj"), (*) => this.Muestra()), A_TrayMenu.Add(Tr("Ajustes"), (*) => (this.Muestra(), this.vista != "ajus" ? this.Ajustes() : 0))
        A_TrayMenu.Add(Tr("Reloj en pantalla completa"), (*) => (this.Muestra(), this.PonGrande(true))), A_TrayMenu.Add()
        A_TrayMenu.Add(Tr("Salir"), (*) => ExitApp()), A_TrayMenu.Default := Tr("Abrir Reloj"), A_TrayMenu.ClickCount := 1
        try TraySetIcon(A_IsCompiled ? A_ScriptFullPath : A_ScriptDir "\RelojModerno.ico")
        A_IconHidden := !this.bandeja, this.tipV := "", this.Tip()
    }

    ; ── Ajustes y datos ────────────────────────────────────────────────
    static llaves := Map("inicio", 1, "bandeja", 1, "despertar", 1, "seguir", 1, "animV", 1, "avisado", 0, "pantallaOn", 1)
    static Lee() {
        f := this.dir "\config.ini", L := (k, d) => IniRead(f, "general", k, d)
        this.idioma := L("idioma", ""), Lengua.Pon(this.idioma = "" ? Lengua.Sistema() : this.idioma)   ; vacío: todavía no lo eligió
        Tema.motor := L("motor", "Automático"), Tema.motor := Tema.motor = "Windows" || Tema.motor = "Fondo de pantalla" ? Tema.motor : "Automático", Tema.material := L("material", "Acrílico"), Tema.modo := L("tema", "Sistema"), Tema.acento := L("acento", "Sistema"), Tema.intens := L("intensidad", "Normal"), Tema.tono := L("tono", "") = "Grafito" ? "Grafito" : "Predeterminado"
        Tema.material := Tema.materiales[this.Ind(Tema.materiales, Tema.material, 3)]
        Tema.LeeVidrio(L)
        if (Tema.acento != "Sistema" && !Tema.colores.Has(Tema.acento))
            Tema.acento := "Sistema"
        Gfx.letra := L("letra", "Nítido"), this.escala := this.Ent(L("interfaz", 100), 100, 90, 125)
        for k, d in this.llaves
            this.%k% := L(k, d) = 1
        hs := ""                                            ; formato de hora: el de Windows hasta que se elija otro
        try hs := RegRead("HKCU\Control Panel\International", "sShortTime", "HH:mm")
        this.h24 := L("h24", InStr(hs, "H", true) || hs = "" ? 1 : 0) = 1
        this.sonidoDef := L("sonido", "Alarma 1"), this.sonar := this.Ent(L("sonar", 5), 5, 1, 30)
        this.sec := L("seccion", "alarmas"), this.winX := L("x", ""), this.winY := L("y", "")
        if !(this.sec ~= "^(alarmas|tempo|crono|mundo|enfoque)$")
            this.sec := "alarmas"
        Flota.que := L("flotante", ""), Flota.x := L("flotX", ""), Flota.y := L("flotY", "")
        this.atajoAbre := L("atajoAbre", ""), this.atajoPlay := L("atajoPlay", "")
    }
    static GuardaCfg() {
        f := this.dir "\config.ini", DirCreate(this.dir)
        if !FileExist(f)
            FileAppend("", f, "UTF-16")
        this.GuardaPos()
        d := Map("motor", Tema.motor, "material", Tema.material, "tema", Tema.modo, "acento", Tema.acento, "intensidad", Tema.intens, "tono", Tema.tono, "letra", Gfx.letra, "interfaz", this.escala
            , "idioma", this.idioma, "h24", this.h24 ? 1 : 0, "sonido", this.sonidoDef, "sonar", this.sonar, "seccion", this.sec, "x", this.winX, "y", this.winY
            , "flotante", Flota.que, "flotX", Flota.x, "flotY", Flota.y, "atajoAbre", this.atajoAbre, "atajoPlay", this.atajoPlay)
        for k in this.llaves
            d[k] := this.%k% ? 1 : 0
        Tema.GuardaVidrio(d)
        for k, v in d
            IniWrite(v, f, "general", k)
    }
    ; alarmas, temporizadores, cronómetro, ciudades y enfoque, en un solo archivo
    static LeeDatos() {
        f := this.dir "\datos.ini"
        if !FileExist(f) {                                  ; la primera vez: lo mismo que trae el Reloj de Windows
            this.alas.Push({id: this.sigId++, h: 7, m: 0, nom: "", dias: "1111100", on: false, son: this.sonidoDef, pospone: 10, pos: ""})
            for n in [1, 3, 5, 10]
                this.temps.Push({id: this.sigId++, nom: "", dur: n * 60000, rest: n * 60000, corre: false, fin: 0})
            return this.GuardaDatos()
        }
        L := (s, k, d := "") => IniRead(f, s, k, d), secs := StrSplit(IniRead(f), "`n")
        this.sigId := this.Ent(L("general", "sigId", 1), 1, 1, 999999)
        for s in secs {
            if (s ~= "^alarma\d+$")
                this.alas.Push({id: this.Ent(L(s, "id"), this.sigId++, 1, 999999), h: this.Ent(L(s, "h"), 7, 0, 23), m: this.Ent(L(s, "m"), 0, 0, 59), nom: L(s, "nom")
                    , dias: (d := L(s, "dias", "0000000")) ~= "^[01]{7}$" ? d : "0000000", on: L(s, "on", 0) = 1, son: L(s, "son", this.sonidoDef), pospone: this.Ent(L(s, "pospone"), 10, 0, 60), pos: L(s, "pos")})
            else if (s ~= "^temp\d+$")
                this.temps.Push({id: this.Ent(L(s, "id"), this.sigId++, 1, 999999), nom: L(s, "nom"), dur: this.Num(L(s, "dur"), 60000), rest: this.Num(L(s, "rest"), 60000), corre: L(s, "corre", 0) = 1, fin: this.Num(L(s, "fin"), 0)})
            else if (s ~= "^ciudad\d+$" && L(s, "zona") != "")
                this.ciudades.Push({nom: L(s, "nom"), zona: L(s, "zona")})
        }
        c := this.cro, c.corre := L("crono", "corre", 0) = 1, c.acum := this.Num(L("crono", "base"), 0), c.t0 := this.Num(L("crono", "t0"), 0), c.vueltas := []
        for v in StrSplit(L("crono", "vueltas"), ",")
            if (v ~= "^\d+$")
                c.vueltas.Push(v + 0)
        e := this.enf
        for k in ["foco", "corto", "largo", "cada"]
            e.%k% := this.Ent(L("enfoque", k), e.%k%, 1, 180)
        e.fase := (v := L("enfoque", "fase", "foco")) ~= "^(foco|corto|largo)$" ? v : "foco", e.n := this.Ent(L("enfoque", "n"), 1, 1, 99)
        e.corre := L("enfoque", "corre", 0) = 1, e.rest := this.Num(L("enfoque", "rest"), this.EnfDur(e.fase)), e.fin := this.Num(L("enfoque", "fin"), 0)
        this.hoy := {dia: L("hoy", "dia"), n: this.Ent(L("hoy", "n"), 0, 0, 999), min: this.Ent(L("hoy", "min"), 0, 0, 99999)}
        for x in this.temps                                 ; los que estaban corriendo siguen: el tiempo pasó igual
            if (x.dur < 1000)
                x.dur := 60000
    }
    static Num(v, d) => v ~= "^-?\d+$" ? v + 0 : d
    static GuardaDatos() {
        o := "[general]`nsigId=" this.sigId "`n"
        for a in this.alas
            o .= "[alarma" A_Index "]`nid=" a.id "`nh=" a.h "`nm=" a.m "`nnom=" this.Limpio(a.nom) "`ndias=" a.dias "`non=" (a.on ? 1 : 0) "`nson=" a.son "`npospone=" a.pospone "`npos=" a.pos "`n"
        for x in this.temps
            o .= "[temp" A_Index "]`nid=" x.id "`nnom=" this.Limpio(x.nom) "`ndur=" x.dur "`nrest=" x.rest "`ncorre=" (x.corre ? 1 : 0) "`nfin=" x.fin "`n"
        for c in this.ciudades
            o .= "[ciudad" A_Index "]`nnom=" c.nom "`nzona=" c.zona "`n"
        c := this.cro, v := ""
        for t in c.vueltas
            v .= (A_Index = 1 ? "" : ",") t
        o .= "[crono]`ncorre=" (c.corre ? 1 : 0) "`nbase=" c.acum "`nt0=" c.t0 "`nvueltas=" v "`n"
        e := this.enf, o .= "[enfoque]`nfoco=" e.foco "`ncorto=" e.corto "`nlargo=" e.largo "`ncada=" e.cada "`nfase=" e.fase "`nn=" e.n "`ncorre=" (e.corre ? 1 : 0) "`nrest=" e.rest "`nfin=" e.fin "`n"
        o .= "[hoy]`ndia=" this.hoy.dia "`nn=" this.hoy.n "`nmin=" this.hoy.min "`n"
        try DirCreate(this.dir), FileOpen(this.dir "\datos.ini", "w", "UTF-16").Write(o)
        this.despSucio := true
    }
    static Limpio(s) => Trim(RegExReplace(s, "[\r\n]+", " "))

    ; ── El paso del tiempo ─────────────────────────────────────────────
    static Ahora() {                                        ; milisegundos del reloj de Windows: sigue contando con la PC suspendida
        DllCall("GetSystemTimeAsFileTime", "int64*", &t := 0)
        return t // 10000
    }
    static Tic(*) {
        n := A_Now, k := SubStr(n, 1, 12), ms := this.Ahora()
        if (k != this.ultMin)
            this.RevisaAlarmas(k), this.ultMin := k, this.despSucio := true
        for a in this.alas
            if (a.pos != "" && n >= a.pos)
                a.pos := "", this.GuardaDatos(), this.Suena("alarma", a)
        for x in this.temps
            if (x.corre && ms >= x.fin)
                x.corre := false, x.rest := 0, this.GuardaDatos(), this.Suena("tempo", x)
        if (this.enf.corre && ms >= this.enf.fin)
            this.FinBloque()
        if (this.sonando && A_TickCount - this.sonando.t0 > this.sonar * 60000)
            this.SinRespuesta()
        if (SubStr(n, 1, 8) != this.hoy.dia)                ; día nuevo: la cuenta del enfoque empieza de cero
            this.hoy := {dia: SubStr(n, 1, 8), n: 0, min: 0}
        this.Pulso(), this.Tip()
        if this.despSucio
            this.Despierta()
    }
    static Pulso() {                                        ; redibuja solo lo que cambia con el tiempo
        if (this.grande && this.visible && A_Min != this.minG)
            this.Refresca()
        else if (this.visible && this.listo && !DllCall("IsIconic", "ptr", this.hwnd) && this.vivos.Length)
            this.Firma() != this.firmaV ? this.Refresca() : this.RefrescaIds(this.vivos*)
        if Flota.que
            Flota.Pinta()
    }
    ; Si entre el último dibujo y ahora se cerró una pregunta, un menú o un editor, redibujar solo lo que cambia
    ; con el tiempo dejaría ver un pedazo de la pantalla nueva sobre la vieja: en ese caso se redibuja todo
    static firmaV := ""
    static Firma() => (this.dlg ? 1 : 0) "|" (this.pop ? 1 : 0) "|" (this.edi ? 1 : 0) "|" (this.sonando ? 1 : 0) "|" this.vista "|" this.sec "|" this.avisoT
    static Vivo(id, x, y, w, h) {
        this.Hit(id, x, y, w, h)
        if !this.zonaAct
            this.vivos.Push(id)
    }
    static RevisaAlarmas(k) {
        p := this.ultMin
        if (p = "" || p >= k)                               ; recién abierto (o Windows atrasó la hora): solo este minuto
            p := SubStr(DateAdd(k "00", -1, "Minutes"), 1, 12)
        falta := DateDiff(k "00", p "00", "Minutes"), perdidas := "", m := p
        loop Min(falta, 2880) {                             ; si la PC estuvo suspendida, revisa todos los minutos que pasaron
            m := SubStr(DateAdd(m "00", 1, "Minutes"), 1, 12), tarde := DateDiff(k "00", m "00", "Minutes"), hm := SubStr(m, 9, 4)
            for a in this.alas
                if (a.on && a.pos = "" && hm = Format("{:02}{:02}", a.h, a.m) && (a.dias = "0000000" || SubStr(a.dias, this.DiaSem(m "00"), 1) = "1")) {
                    if (a.dias = "0000000")
                        a.on := false, this.GuardaDatos()
                    if (tarde <= 15)
                        this.Suena("alarma", a, tarde > 1)
                    else
                        perdidas .= (perdidas = "" ? "" : ", ") this.HoraT(a.h, a.m) (this.h24 ? "" : " " Tr(this.AmPm(a.h))) (a.nom = "" ? "" : " (" a.nom ")")
                }
        }
        if (perdidas != "")
            this.Pregunta("No sonaron algunas alarmas", "La PC estaba apagada o suspendida a la hora de: " perdidas ".", [["Aceptar", 0]]), this.Muestra()
    }
    static DiaSem(t) => (w := FormatTime(t, "WDay")) = 1 ? 7 : w - 1      ; 1 lunes … 7 domingo
    static ProximaDe(a) {                                   ; cuándo suena: AAAAMMDDHHMMSS, o vacío si está apagada
        if !a.on
            return ""
        if (a.pos != "")
            return a.pos
        hoy := SubStr(A_Now, 1, 8)
        loop 8 {
            t := SubStr(DateAdd(hoy, A_Index - 1, "Days"), 1, 8) Format("{:02}{:02}00", a.h, a.m)
            if (t > A_Now && (a.dias = "0000000" || SubStr(a.dias, this.DiaSem(t), 1) = "1"))
                return t
        }
        return ""
    }
    static LaProxima() {
        b := 0
        for a in this.alas
            if ((t := this.ProximaDe(a)) != "" && (!b || t < b.t))
                b := {t: t, a: a}
        return b
    }
    static FaltaT(t) {                                      ; «Suena en 9 h 12 min»
        if (t = "")
            return ""
        s := DateDiff(t, A_Now, "Seconds"), m := Ceil(s / 60), d := m // 1440, h := Mod(m // 60, 24), mi := Mod(m, 60)
        if (m <= 1)
            return "Suena en menos de 1 min"
        return "Suena en " (d ? d " d " : "") (d || h ? h " h " : "") (d ? "" : mi " min")
    }
    static CuandoT(t) {                                     ; «mañana 07:30», «lunes 07:30»
        if (t = "")
            return ""
        d := DateDiff(SubStr(t, 1, 8), SubStr(A_Now, 1, 8), "Days"), h := this.HoraT(SubStr(t, 9, 2) + 0, SubStr(t, 11, 2) + 0) (this.h24 ? "" : " " Tr(this.AmPm(SubStr(t, 9, 2) + 0)))
        return (d = 0 ? Tr("hoy") : d = 1 ? Tr("mañana") : this.NomDia(this.DiaSem(t))) " " h
    }
    static ProxT(pr) => Tr("Próxima alarma:") " " this.CuandoT(pr.t) " · " Tr(this.FaltaT(pr.t))

    ; ── Textos de hora y fecha ─────────────────────────────────────────
    static HoraT(h, m, s := -1) {
        t := Format("{:02}", m) (s >= 0 ? Format(":{:02}", s) : "")
        return (this.h24 ? Format("{:02}", h) : Mod(h + 11, 12) + 1) ":" t
    }
    static AmPm(h) => this.h24 ? "" : h < 12 ? "a. m." : "p. m."
    static Dur(ms, cent := false) {                         ; 1:02:03 · 02:03 · con centésimas: 02:03,45
        ms := Max(0, Integer(ms)), s := ms // 1000, h := s // 3600, m := Mod(s // 60, 60), ss := Mod(s, 60)
        t := h ? h ":" Format("{:02}:{:02}", m, ss) : Format("{:02}:{:02}", m, ss)
        return cent ? t (Lengua.lang = "en" ? "." : ",") Format("{:02}", Mod(ms // 10, 100)) : t
    }
    static DurArriba(ms) => this.Dur(Ceil(Max(0, ms) / 1000) * 1000)      ; lo que falta: 4,3 s se muestra como 00:05
    static DurLarga(ms) {                                   ; «5 min», «1 h 30 min», «45 s»
        s := Round(ms / 1000), h := s // 3600, m := Mod(s // 60, 60), ss := Mod(s, 60)
        return Trim((h ? h " h " : "") (m ? m " min " : "") (ss ? ss " s" : ""))
    }
    static NomDia(i, corto := false) {
        static es := ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"], en := ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        n := Lengua.lang = "en" ? en[i] : es[i]
        return corto ? SubStr(n, 1, 3) : n
    }
    static Letra(i) => SubStr(Lengua.lang = "en" ? "MTWTFSS" : "LMMJVSD", i, 1)
    static FechaT(t) {                                      ; «martes, 22 de diciembre de 2026»
        static es := ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
        static en := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        d := SubStr(t, 7, 2) + 0, m := SubStr(t, 5, 2) + 0, a := SubStr(t, 1, 4), w := this.NomDia(this.DiaSem(t))
        return Lengua.lang = "en" ? w ", " en[m] " " d ", " a : w ", " d " de " es[m] " de " a
    }
    static DiasT(d) {
        if (d = "0000000")
            return "Solo una vez"
        if (d = "1111111")
            return "Todos los días"
        if (d = "1111100")
            return "Lunes a viernes"
        if (d = "0000011")
            return "Fines de semana"
        r := ""
        loop 7
            if (SubStr(d, A_Index, 1) = "1")
                r .= (r = "" ? "" : ", ") this.NomDia(A_Index, true)
        return r
    }

    ; ── Sonar ──────────────────────────────────────────────────────────
    static sonidos := []
    static ArmaSonidos() {                                  ; los sonidos de alarma que trae Windows
        L := [], m := A_WinDir "\Media\"
        loop 10
            if FileExist(f := m Format("Alarm{:02}.wav", A_Index))
                L.Push(["Alarma " A_Index, f])
        loop 10
            if FileExist(f := m Format("Ring{:02}.wav", A_Index))
                L.Push(["Timbre " A_Index, f])
        if !L.Length
            L.Push(["Pitido de Windows", ""])
        this.sonidos := L
        if (this.RutaSon(this.sonidoDef) = "" && !InStr(this.sonidoDef, "\"))
            this.sonidoDef := L[1][1]
    }
    static RutaSon(nom) {
        for q in this.sonidos
            if (q[1] = nom)
                return q[2]
        if (InStr(nom, "\") && FileExist(nom))              ; un archivo propio
            return nom
        return this.sonidos.Length ? this.sonidos[1][2] : ""
    }
    static NomSon(nom) => InStr(nom, "\") ? RegExReplace(nom, ".*\\") : nom
    static ListaSon(actual) {                               ; para la lista desplegable: los de Windows, el propio y «Elegir…»
        L := []
        for q in this.sonidos
            L.Push(q[1])
        if InStr(actual, "\")
            L.Push(this.NomSon(actual))
        L.Push("Elegir un archivo .wav…")
        return L
    }
    static IndSon(actual) {
        for q in this.sonidos
            if (q[1] = actual)
                return A_Index
        return InStr(actual, "\") ? this.sonidos.Length + 1 : 1
    }
    static Sonido(nom, repite := false) {                   ; vacío: calla
        SetTimer(this.fPita, 0)
        try DllCall("winmm\PlaySoundW", "ptr", 0, "ptr", 0, "uint", 0)
        if (nom = "")
            return
        r := this.RutaSon(nom)
        if (r != "" && DllCall("winmm\PlaySoundW", "wstr", r, "ptr", 0, "uint", 0x20003 | (repite ? 8 : 0)))
            return
        this.Pita()                                         ; sin archivo de sonido: el aviso de Windows
        if repite
            SetTimer(this.fPita, 1100)
    }
    static Pita(*) => DllCall("MessageBeep", "uint", 0x30)
    ; que la PC no se duerma y la pantalla no se apague: mientras suena algo, o con el reloj en pantalla completa
    static Despierto() => DllCall("SetThreadExecutionState", "uint", this.sonando || this.grande && this.pantallaOn ? 0x80000003 : 0x80000000)
    static probando := ""
    static Prueba(nom) {                                    ; escuchar un sonido en el editor; tocar de nuevo lo calla
        if (this.probando = nom)
            return (this.probando := "", this.Sonido(""), this.Refresca())
        this.probando := nom, this.Sonido(nom), SetTimer(() => (this.probando := "", this.Refresca()), -4000), this.Refresca()
    }
    static Suena(tipo, r, tarde := false) {
        if this.sonando
            return this.cola.Push([tipo, r, tarde])
        this.probando := "", this.sonando := {tipo: tipo, r: r, t0: A_TickCount, tarde: tarde, h: A_Hour + 0, m: A_Min + 0}, this.Despierto()
        this.Sonido(tipo = "alarma" ? r.son : this.sonidoDef, true)
        this.pop := 0, this.vista := "edit", this.Muestra(true), this.Refresca()
        if Flota.que
            Flota.Pinta()
    }
    static Calla(que := "") {                               ; que: «posponer», «mas1» (un minuto más), o nada
        if !(s := this.sonando)
            return
        this.Sonido(""), this.sonando := 0, this.Despierto()
        if (!this.fijada && !this.grande)
            WinSetAlwaysOnTop(0, this.hwnd)
        if (que = "posponer" && s.tipo = "alarma") {
            n := s.r.pospone ? s.r.pospone : 10, s.r.pos := DateAdd(A_Now, n, "Minutes")
            this.Aviso("Pospuesta " n " minutos")
        } else if (que = "mas1" && s.tipo = "tempo")
            s.r.rest := 60000, s.r.fin := this.Ahora() + 60000, s.r.corre := true
        else if (s.tipo = "tempo")
            s.r.rest := s.r.dur                             ; queda listo para usarlo de nuevo
        this.GuardaDatos()
        if this.cola.Length {
            q := this.cola.RemoveAt(1)
            SetTimer(() => this.Suena(q*), -500)
        }
        this.Refresca()
        if Flota.que
            Flota.Pinta()
    }
    static SinRespuesta() {                                 ; sonó varios minutos sin que nadie la apague
        s := this.sonando, pos := s.tipo = "alarma" && s.r.pospone
        this.Calla(pos ? "posponer" : "")
        this.Aviso(pos ? "Nadie la apagó: se pospuso sola" : "Sonó " this.sonar " minutos y se apagó sola")
    }

    ; ── Despertar la PC ────────────────────────────────────────────────
    ; Una tarea programada de Windows con «Activar el equipo para ejecutar esta tarea», un minuto antes
    ; de lo próximo que tiene que sonar. Si la PC está suspendida, Windows la despierta y el Reloj suena.
    static ProxEvento() {
        b := "", ms := this.Ahora()
        if (pr := this.LaProxima())
            b := pr.t
        for x in this.temps                                 ; (b vacío va primero: comparar una fecha con "" da error)
            if (x.corre && (t := DateAdd(A_Now, Max(0, (x.fin - ms) // 1000), "Seconds")) && (b = "" || t < b))
                b := t
        if (this.enf.corre && (t := DateAdd(A_Now, Max(0, (this.enf.fin - ms) // 1000), "Seconds")) && (b = "" || t < b))
            b := t
        return b
    }
    static Despierta() {
        this.despSucio := false
        t := this.despertar ? this.ProxEvento() : ""
        if (t != "") {
            if (DateDiff(t, A_Now, "Seconds") < 120)        ; está por sonar: no vale la pena cambiar la tarea
                return
            t := DateAdd(t, -60, "Seconds")
        }
        if (t = this.despT)
            return
        try {
            s := ComObject("Schedule.Service"), s.Connect(), f := s.GetFolder("\")
            if (t = "") {
                try f.DeleteTask(this.tarea, 0)
            } else
                f.RegisterTask(this.tarea, this.TareaXml(t), 6, "", "", 3)
            this.despT := t, this.despMal := ""
        } catch as e
            this.despT := t, this.despMal := e.Message
    }
    static BorraTarea() {
        try (s := ComObject("Schedule.Service"), s.Connect(), s.GetFolder("\").DeleteTask(this.tarea, 0))
        this.despT := ""
    }
    static TareaXml(t) {
        x := (s) => StrReplace(StrReplace(StrReplace(StrReplace(s, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"), '"', "&quot;")
        exe := A_IsCompiled ? A_ScriptFullPath : A_AhkPath, arg := (A_IsCompiled ? "" : '"' A_ScriptFullPath '" ') "/despierta"
        return '<?xml version="1.0" encoding="UTF-16"?><Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">'
            . '<RegistrationInfo><Author>Reloj Moderno</Author><Description>' x(Tr("Despierta la PC un minuto antes de una alarma o un temporizador de Reloj Moderno.")) '</Description></RegistrationInfo>'
            . '<Triggers><TimeTrigger><StartBoundary>' FormatTime(t, "yyyy-MM-dd") "T" FormatTime(t, "HH:mm:ss") '</StartBoundary><Enabled>true</Enabled></TimeTrigger></Triggers>'
            . '<Principals><Principal id="Author"><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>'
            . '<Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>'
            . '<AllowHardTerminate>true</AllowHardTerminate><StartWhenAvailable>false</StartWhenAvailable><RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>'
            . '<IdleSettings><StopOnIdleEnd>false</StopOnIdleEnd><RestartOnIdle>false</RestartOnIdle></IdleSettings><AllowStartOnDemand>true</AllowStartOnDemand>'
            . '<Enabled>true</Enabled><Hidden>true</Hidden><RunOnlyIfIdle>false</RunOnlyIfIdle><WakeToRun>true</WakeToRun><ExecutionTimeLimit>PT5M</ExecutionTimeLimit><Priority>7</Priority></Settings>'
            . '<Actions Context="Author"><Exec><Command>' x(exe) '</Command><Arguments>' x(arg) '</Arguments></Exec></Actions></Task>'
    }
    static Tip() {                                          ; lo que se lee al pasar el mouse por el reloj junto a la hora
        if !this.bandeja
            return
        t := "Reloj Moderno", ms := this.Ahora()
        for x in this.temps
            if x.corre {
                t .= "`n" this.NomTempo(x) ": " this.DurArriba(x.fin - ms)
                break
            }
        if this.enf.corre
            t .= "`n" Tr(this.FaseT()) ": " this.DurArriba(this.enf.fin - ms)
        if this.cro.corre
            t .= "`n" Tr("Cronómetro") ": " this.Dur(this.CroTotal())
        if (pr := this.LaProxima())
            t .= "`n" Tr("Próxima alarma:") " " this.CuandoT(pr.t)
        if (t != this.tipV)
            this.tipV := t, A_IconTip := SubStr(t, 1, 127)
    }

    ; ── Ventana ────────────────────────────────────────────────────────
    static Mensaje(tit, txt) => this.Pregunta(tit, txt, [["Aceptar", 0]])
    static Responde(i, *) {
        if !this.dlg
            return
        f := this.dlg.bot[i][2], this.dlg := 0, this.foco := ""
        if f
            f.Call()
        this.Refresca()
    }
    static Parte(t, w, tam) {                               ; corta un texto en renglones que entren en el ancho
        L := []
        loop parse t, "`n" {
            r := ""
            for p in StrSplit(A_LoopField, " ") {
                n := r (r = "" ? "" : " ") p
                if (Gfx.MideC(n, tam) <= w) {
                    r := n
                    continue
                }
                if (r != "")
                    L.Push(r)
                while (Gfx.MideC(p, tam) > w) {              ; rutas largas sin espacios
                    k := StrLen(p)
                    while (k > 1 && Gfx.MideC(SubStr(p, 1, k), tam) > w)
                        k--
                    L.Push(SubStr(p, 1, k)), p := SubStr(p, k + 1)
                }
                r := p
            }
            L.Push(r)
        }
        return L
    }
    static Mia(h) => h = this.hwnd
    ; El dibujo en memoria no necesita un DC de pantalla. Al abrir se prepara
    ; antes de hacer visible la ventana. WM_PAINT también usa esta misma rutina.
    static Renderiza(pw, ph) {
        if (!Gfx.g || Gfx.w != pw || Gfx.h != ph || this.escUsada != Gfx.esc)
            Gfx.Lienzo(pw, ph), this.escUsada := Gfx.esc, this.sucio := "todo"
        z := this.sucio, this.sucio := "", k := Gfx.esc
        if (z != "") {
            ah := A_TickCount, this.dt := Min(40, ah - this.tPrev), this.tPrev := ah, this.animando := this.sigue := false
            if z is Array {
                for q in z
                    this.Pinta(pw / k, ph / k, [q[1], q[2], q[3] - q[1], q[4] - q[2]])
            } else
                this.Pinta(pw / k, ph / k)
            for id, v in this.anim
                if (this.sobre == id ? v < 1 : true)
                    this.animando := true
            if this.sigue
                SetTimer(this.fCuadro, -10)
            else if this.animando
                SetTimer(this.fAnima, -10)
        }
        DllCall("gdiplus\GdipFlush", "ptr", Gfx.g, "int", 1)
        DllCall("GdiFlush")
    }
    static MPinta(w, l, m, h) {
        if !this.Mia(h)
            return
        Critical
        if (DllCall("IsIconic", "ptr", h) || !DllCall("IsWindowVisible", "ptr", h)) {
            ; Conserva la última imagen real aunque Windows informe un tamaño de ícono.
            DllCall("ValidateRect", "ptr", h, "ptr", 0)
            return 0
        }
        if this.pintando {
            DllCall("ValidateRect", "ptr", h, "ptr", 0), this.repinta := true
            return 0
        }
        this.Medida(&pw, &ph)
        if (!Gfx.g || Gfx.w != pw || Gfx.h != ph || this.escUsada != Gfx.esc)
            this.sucio := "todo"
        if (this.sucio = "todo")
            DllCall("InvalidateRect", "ptr", h, "ptr", 0, "int", 0)
        this.pintando := true, this.repinta := false
        ps := Buffer(80, 0), dc := DllCall("BeginPaint", "ptr", h, "ptr", ps, "ptr")
        try {
            i := A_PtrSize + 4                              ; PAINTSTRUCT.rcPaint
            x := NumGet(ps, i, "int"), y := NumGet(ps, i + 4, "int")
            an := NumGet(ps, i + 8, "int") - x, al := NumGet(ps, i + 12, "int") - y
            if (dc && pw > 0 && ph > 0 && an > 0 && al > 0) {
                this.Renderiza(pw, ph)
                ; Una transición rápida puede interrumpir hasta un hilo crítico.
                this.Medida(&actualW, &actualH)
                if (actualW != pw || actualH != ph || this.escUsada != Gfx.esc)
                    this.repinta := true
                else if !this.minimizada {
                    de := Tema.falso ? Papel.Junta(x, y, an, al) : Gfx.hdc
                    DllCall("BitBlt", "ptr", dc, "int", x, "int", y, "int", an, "int", al, "ptr", de, "int", x, "int", y, "uint", 0xCC0020)
                    DllCall("GdiFlush")
                }
            }
        } finally {
            DllCall("EndPaint", "ptr", h, "ptr", ps)
            this.pintando := false
        }
        if (!this.minimizada && (this.repinta || this.sucio != ""))
            this.Refresca()
        return 0
    }
    static Medida(&w, &h) {
        r := Buffer(16, 0), DllCall("GetClientRect", "ptr", this.hwnd, "ptr", r)
        w := NumGet(r, 8, "int"), h := NumGet(r, 12, "int")
    }
    static Refresca() {
        if this.listo
            Rueda.Vence(), this.sucio := "todo", DllCall("InvalidateRect", "ptr", this.hwnd, "ptr", 0, "int", 0)
    }
    static Anima() => this.RefrescaIds(this.sobre, this.anim*)
    static MCalcula(w, l, m, h) {
        if this.Mia(h)
            return 0                                        ; todo el rectángulo es cliente
    }
    static XY(l) => [(l << 48 >> 48) / Gfx.esc, (l << 32 >> 48) / Gfx.esc]
    static XYp(l) {
        b := Buffer(8), NumPut("int", l << 48 >> 48, "int", l << 32 >> 48, b)
        DllCall("ScreenToClient", "ptr", this.hwnd, "ptr", b)
        return [NumGet(b, 0, "int") / Gfx.esc, NumGet(b, 4, "int") / Gfx.esc]
    }
    static MActivaNC(w, l, m, h) {                          ; el material no se apaga al perder el foco
        if !this.Mia(h)
            return
        ; Al recuperar el foco, Windows aprovecha este aviso para dibujar su barra de título
        ; clásica encima. Se responde con la ventana "oculta" para él, así no dibuja nada.
        e := DllCall("GetWindowLongPtrW", "ptr", h, "int", -16, "ptr")
        if (e & 0x10000000)
            DllCall("SetWindowLongPtrW", "ptr", h, "int", -16, "ptr", e & ~0x10000000)
        r := DllCall("DefWindowProcW", "ptr", h, "uint", 0x86, "ptr", 1, "ptr", -1, "ptr")
        if (e & 0x10000000)
            DllCall("SetWindowLongPtrW", "ptr", h, "int", -16, "ptr", e)
        return r
    }
    static MSinMarco(w, l, m, h) {
        if this.Mia(h)
            return 0
    }
    static medio := 0
    static RefrescaIds(ids*) {                              ; redibuja solo los elementos indicados
        if (this.sucio = "todo")
            return
        z := this.sucio is Array ? this.sucio : [], k := Gfx.esc
        for id in ids {
            if !this.rects.Has(id)
                continue
            ; la zona va justo sobre píxeles enteros: con la interfaz agrandada, un borde a mitad de píxel deja una rayita
            r := this.rects[id], n := [(Floor((r[1] - 3) * k) + this.medio) / k, (Floor((r[2] - 3) * k) + this.medio) / k, (Ceil((r[1] + r[3] + 3) * k) + this.medio) / k, (Ceil((r[2] + r[4] + 3) * k) + this.medio) / k], i := z.Length
            b := Buffer(16), NumPut("int", Round(n[1] * k) + 1, "int", Round(n[2] * k) + 1, "int", Round(n[3] * k) - 1, "int", Round(n[4] * k) - 1, b)   ; la ventana se actualiza un píxel adentro de lo que se redibuja
            DllCall("InvalidateRect", "ptr", this.hwnd, "ptr", b, "int", 0)
            while i > 0 {                                   ; junta las zonas que se tocan; las lejanas van por separado
                q := z[i], u := [Min(n[1], q[1]), Min(n[2], q[2]), Max(n[3], q[3]), Max(n[4], q[4])]
                if (z.Length > 4 || (u[3] - u[1]) * (u[4] - u[2]) <= 1.25 * ((n[3] - n[1]) * (n[4] - n[2]) + (q[3] - q[1]) * (q[4] - q[2])))
                    n := u, z.RemoveAt(i), i := z.Length
                else
                    i--
            }
            z.Push(n)
        }
        if z.Length
            this.sucio := z
    }
    static MZona(w, l, m, h) {                              ; se arrastra desde el título; el tamaño es fijo
        if !this.Mia(h)
            return
        p := this.XYp(l), q := this.Busca(p[1], p[2])
        return p[2] < 42 && !q && !this.grande ? 2 : 1
    }
    static MActiva(w, l, m, h) {
        if !this.Mia(h)
            return
        this.activa := (w & 0xFFFF) != 0
        if !this.activa
            this.pop := 0
        this.Refresca()
    }
    static MTam(w, l, m, h) {
        if !this.Mia(h)
            return
        if (w = 1) {                                        ; SIZE_MINIMIZED
            this.minimizada := true, this.copiaCompleta := false
            return
        }
        if (w != 0 && w != 2)
            return
        transicion := this.minimizada
        this.minimizada := false
        this.Refresca()
        if (transicion && !this.abriendo && !this.pintando && DllCall("IsWindowVisible", "ptr", h))
            this.PresentaYa()
    }
    static MDpi(w, l, m, h) {
        if !this.Mia(h)
            return
        this.dpi := w & 0xFFFF, Gfx.esc := this.dpi / 96 * this.escala / 100
        DllCall("SetWindowPos", "ptr", h, "ptr", 0, "int", x := NumGet(l, 0, "int"), "int", y := NumGet(l, 4, "int"), "int", NumGet(l, 8, "int") - x, "int", NumGet(l, 12, "int") - y, "uint", 0x14)
        return 0
    }
    static MCambio(w, l, m, h) {
        if (this.Mia(h) && w = 0x14)                        ; cambió el fondo de pantalla
            Papel.clave := "", SetTimer(this.fCuadro, -1500)
        if (this.Mia(h) && (Tema.modo = "Sistema" || Tema.acento = "Sistema"))
            SetTimer(ObjBindMethod(this, "AplicaTema"), -300)
    }
    static temaPend := false
    static AplicaTema() {
        if !this.visible {                                  ; escondida: se aplica al mostrarla (ver Ejecutar Moderno)
            this.temaPend := true
            return
        }
        this.temaPend := false, Tema.Aplica(this.hwnd), this.Refresca()
    }
    static MCursor(w, l, m, h) {
        if (!this.Mia(h) || w != h || (l & 0xFFFF) != 1)
            return
        DllCall("SetCursor", "ptr", DllCall("LoadCursor", "ptr", 0, "ptr", this.cursorI ? 32513 : 32512, "ptr"))
        return 1
    }
    static ayudas := Map("b.ajus", "Ajustes (Ctrl+,)", "b.gran", "Reloj en pantalla completa (F11)", "w.cerrar", "Cerrar", "w.min", "Minimizar", "c.pp", "Empezar o pausar (Espacio)", "c.vu", "Vuelta (V)", "c.re", "Reiniciar (R)"
        , "c.fl", "Mostrar en una ventanita", "e.pp", "Empezar o pausar (Espacio)", "e.sa", "Pasar al siguiente bloque", "e.re", "Empezar de nuevo", "e.fl", "Mostrar en una ventanita"), gAy := 0
    static sueltos := 0                                     ; movimientos seguidos con el botón suelto (ver MMueve)
    static Ayuda(ver := 1) {                                ; cartelito con el nombre del botón
        if this.gAy
            this.gAy.Destroy(), this.gAy := 0
        id := this.sobre
        if (!ver || !this.ayudas.Has(id) || !this.rects.Has(id) || this.pop || this.dlg || !this.activa || this.presion != "")
            return
        P := Tema.P, k := Gfx.esc, r := this.rects[id], t := this.ayudas[id], w := Round((Gfx.Mide(t, 12.5) + 24) * k), h := Round(30 * k)
        g := this.gAy := Gui("-Caption +ToolWindow +E0x08000020 -DPIScale +Owner" this.hwnd), g.BackColor := Format("{:06X}", P.tarjeta & 0xFFFFFF), g.MarginX := g.MarginY := 0
        dc := DllCall("GetDC", "ptr", 0, "ptr"), sis := DllCall("GetDeviceCaps", "ptr", dc, "int", 90), DllCall("ReleaseDC", "ptr", 0, "ptr", dc)
        g.SetFont("s" Round(12.5 * k * 72 / sis, 1) " c" (P.oscuro ? "F2F2F2" : "1B1B1B"), "Segoe UI"), g.Add("Text", "x0 y0 w" w " h" h " Center 0x200", t)
        b := Buffer(8), NumPut("int", Round((r[1] + r[3] / 2) * k) - w // 2, "int", Round(r[2] > 300 ? (r[2] - 38) * k : (r[2] + r[4] + 6) * k), b), DllCall("ClientToScreen", "ptr", this.hwnd, "ptr", b)
        Tema.Dwm(g.Hwnd, 33, 3), Tema.Dwm(g.Hwnd, 20, P.oscuro), g.Show("NA x" Max(0, NumGet(b, 0, "int")) " y" NumGet(b, 4, "int") " w" w " h" h)
    }
    static Busca(x, y) {
        i := this.hits.Length
        while i > 0 {
            q := this.hits[i--]
            if (x >= q.x && x < q.x + q.w && y >= q.y && y < q.y + q.h)
                return q
        }
        return 0
    }
    static MMueve(w, l, m, h) {
        if !this.Mia(h) {
            if (this.sobre != "" && !this.arrastre)
                this.PonSobre(0)
            return
        }
        Critical
        p := this.XY(l), this.mx := p[1], this.my := p[2]
        ; se soltó el botón y el aviso no llegó: lo corta, pero solo si dos movimientos seguidos lo ven suelto
        ; (justo al apretar, Windows a veces todavía no lo cuenta como apretado)
        this.sueltos := this.arrastre && !Gfx.BotonAbajo() ? this.sueltos + 1 : 0
        if (this.sueltos >= 2) {
            this.arrastre := 0, this.presion := "", this.sueltos := 0, DllCall("ReleaseCapture"), this.Refresca()
            return 0
        }
        if this.sueltos                                     ; la primera vez solo espera: no mueve nada
            return 0
        if this.arrastre {
            this.arrastre.Call(p[1], p[2])
            if !(this.presion = "barra.ajus" && Rueda.Muestra("ajus"))
                this.Refresca()
            return 0
        }
        t := Buffer(24, 0), NumPut("uint", 24, "uint", 2, "ptr", h, t), DllCall("TrackMouseEvent", "ptr", t)
        this.PonSobre(this.Busca(p[1], p[2]))
        return 0
    }
    static PonSobre(q) {
        id := q ? q.id : "", this.cursorI := q && q.texto
        if (id != this.sobre)
            this.Ayuda(0), SetTimer(this.fAyuda, this.ayudas.Has(id) ? -600 : 0), ant := this.sobre, this.sobre := id, this.RefrescaIds(ant, id)
    }
    static MSale(w, l, m, h) {
        if !this.Mia(h)
            return
        if !this.arrastre
            this.PonSobre(0)
        if (m = 0x2A2)                                      ; al salir del botón, Windows repintaba el marco clásico
            return 0
    }
    ; Con la barra de título siempre puesta, cambiar el título o el ícono hace que Windows
    ; repinte su marco clásico encima de la ventana. Se hace con la ventana "oculta" para él.
    static MSinRepinte(w, l, m, h) {
        if (!this.Mia(h) || !DllCall("IsWindowVisible", "ptr", h))
            return
        e := DllCall("GetWindowLongPtrW", "ptr", h, "int", -16, "ptr")
        DllCall("SetWindowLongPtrW", "ptr", h, "int", -16, "ptr", e & ~0x10000000)
        r := DllCall("DefWindowProcW", "ptr", h, "uint", m, "ptr", w, "ptr", l, "ptr")
        DllCall("SetWindowLongPtrW", "ptr", h, "int", -16, "ptr", e)
        return r
    }
    static MBaja(w, l, m, h) {
        if !this.Mia(h)
            return
        Critical
        this.Ayuda(0), p := this.XY(l), q := this.Busca(p[1], p[2]), DllCall("SetCapture", "ptr", h)
        this.presion := q ? q.id : ""
        if (this.captura != "" && !(q && q.id = "at" this.captura))
            this.captura := "", this.PonAtajos()
        if !(q && this.eds.Has(q.id))
            this.foco := ""
        if !(q && SubStr(q.id, 1, 3) = "pk.")
            this.pickF := "", this.pickBuf := ""
        if (q && q.baja)
            q.baja.Call(p[1], p[2], m = 0x203), this.Refresca()
        else if q
            this.RefrescaIds(q.id)
        else
            this.Refresca()
        return 0
    }
    static MSube(w, l, m, h) {
        if !this.Mia(h)
            return
        Critical
        p := this.XY(l), q := this.Busca(p[1], p[2]), id := this.presion
        this.presion := "", this.arrastre := 0
        DllCall("ReleaseCapture"), Critical("Off")
        if (q && q.id = id && q.fn && (SubStr(id, 1, 3) = "dlg" || id = "w.cerrar"))
            SetTimer(q.fn, -1)                              ; fuera del mensaje del mouse: puede abrir un cuadro de Windows o cerrar el programa
        else if (q && q.id = id && q.fn)
            q.fn.Call()
        this.Refresca()
        return 0
    }
    static MSuelta(w, l, m, h) {
        if this.Mia(h)
            this.arrastre := 0, this.presion := ""
    }
    static MDer(w, l, m, h) {
        if !this.Mia(h)
            return
        p := this.XY(l), this.mx := p[1], this.my := p[2], q := this.Busca(p[1], p[2])
        if (q && q.der)
            q.der.Call(), this.Refresca()
        return 0
    }
    static MRueda(w, l, m, h) {
        Critical
        d := (w << 32 >> 48) / 120, p := this.XYp(l), k := ""
        for id, fn in this.picks                            ; la rueda sobre un número del editor lo cambia
            if (this.rects.Has(id) && (r := this.rects[id]) && p[1] >= r[1] && p[1] < r[1] + r[3] && p[2] >= r[2] && p[2] < r[2] + r[4]) {
                fn.Call(d > 0 ? 1 : -1), this.Refresca()
                return 0
            }
        for id, q in this.lim
            if (q.max > 0 && p[1] >= q.x && p[1] < q.x + q.w && p[2] >= q.y && p[2] < q.y + q.h && (!this.pop || id = "pop") && !this.dlg)
                k := id
        if (k != "")
            Rueda.Gira(k, -d * 90)
        return 0
    }
    static MSistema(w, l, m, h) {
        if !this.Mia(h)
            return
        k := w & 0xFFF0, n := k = 0xF020 ? 6 : k = 0xF030 ? 3 : k = 0xF120 ? 9 : 0
        if n {
            this.Estado(n)
            return 0
        }
    }
    static Late() {
        if (!this.activa || this.foco = "" || DllCall("IsIconic", "ptr", this.hwnd))
            return
        this.parpadeo := !this.parpadeo, this.RefrescaIds(this.foco)
    }
    static MMovida(w, l, m, h) {
        if (!this.Mia(h) || !Tema.falso)
            return
        b := Buffer(8, 0), DllCall("ClientToScreen", "ptr", h, "ptr", b), k := this.previo, this.previo := ""
        if (k == NumGet(b, 0, "int") "|" NumGet(b, 4, "int") && Papel.lista == Papel.Llave(h)) {      ; ya lo armó Adelanta antes de moverse
            dc := DllCall("GetDCEx", "ptr", h, "ptr", 0, "uint", 0xA, "ptr")
            DllCall("BitBlt", "ptr", dc, "int", 0, "int", 0, "int", Gfx.w, "int", Gfx.h, "ptr", Papel.jdc, "int", 0, "int", 0, "uint", 0xCC0020)
            DllCall("ReleaseDC", "ptr", h, "ptr", dc), DllCall("GdiFlush")
            return
        }
        if (Papel.Vivo() && Gfx.g && !this.pintando && this.sucio = "" && Papel.lista == Papel.Llave(h)) {
            ; vidrio en vivo: mientras se arrastra, Windows no deja correr los temporizadores ni siempre redibuja,
            ; así que en cada movimiento se copia lo de atrás y se dibuja acá mismo
            Critical
            Papel.Junta(0, 0, Gfx.w, Gfx.h, NumGet(b, 0, "int"), NumGet(b, 4, "int"))
            dc := DllCall("GetDCEx", "ptr", h, "ptr", 0, "uint", 0xA, "ptr")
            DllCall("BitBlt", "ptr", dc, "int", 0, "int", 0, "int", Gfx.w, "int", Gfx.h, "ptr", Papel.jdc, "int", 0, "int", 0, "uint", 0xCC0020)
            DllCall("ReleaseDC", "ptr", h, "ptr", dc), DllCall("GdiFlush")
            return
        }
        if (k == NumGet(b, 0, "int") "|" NumGet(b, 4, "int") && Papel.lista == Papel.Llave(h)) {
            dc := DllCall("GetDCEx", "ptr", h, "ptr", 0, "uint", 0xA, "ptr")
            DllCall("BitBlt", "ptr", dc, "int", 0, "int", 0, "int", Gfx.w, "int", Gfx.h, "ptr", Papel.jdc, "int", 0, "int", 0, "uint", 0xCC0020)
            DllCall("ReleaseDC", "ptr", h, "ptr", dc), DllCall("GdiFlush")
            return
        }
        DllCall("InvalidateRect", "ptr", h, "ptr", 0, "int", 0), DllCall("UpdateWindow", "ptr", h)
    }
    static Adelanta(x, y) {
        this.previo := "", this.Medida(&pw, &ph)
        WinGetPos(&vx, &vy, , , this.hwnd)
        if (vx = x && vy = y || !Gfx.g || Gfx.w != pw || Gfx.h != ph || this.sucio = "todo" || DllCall("IsIconic", "ptr", this.hwnd))
            return
        Papel.Junta(0, 0, pw, ph, x, y), this.previo := x "|" y
        if GetKeyState("LButton", "P")                      ; arrastrando: espera al comienzo de un cuadro, así el movimiento y el fondo salen juntos
            try DllCall("dwmapi\DwmFlush")
    }
    static MUbica(w, l, m, h) {
        if (!this.Mia(h) || !Tema.falso || !Gfx.g || this.abriendo || this.minimizada)
            return
        i := 2 * A_PtrSize                                  ; WINDOWPOS.x
        if !(NumGet(l, i + 16, "uint") & 2)
            this.Adelanta(NumGet(l, i, "int"), NumGet(l, i + 4, "int"))
    }
    ; Conservar WS_CAPTION permite pedir las animaciones de Windows. El marco
    ; queda a cargo de MCalcula y MZona durante toda la vida de la ventana.
    static abriendo := false, minimizada := false, copiaCompleta := false
    static AlternaAnim() {
        this.animV := !this.animV
        Tema.Dwm(this.hwnd, 3, !this.animV)
    }
    static Presenta(maximizada := false) {
        h := this.hwnd, antes := A_IsCritical
        Critical
        this.abriendo := true, this.copiaCompleta := false
        try {
            Tema.Dwm(h, 3, 1), this.Cubre(true)
            this.Medida(&pw, &ph)
            if (!maximizada && pw > 0 && ph > 0 && !this.pintando) {
                this.pintando := true, this.sucio := "todo"
                try
                    this.Renderiza(pw, ph)
                finally
                    this.pintando := false
            }
            if maximizada {
                ; Conservar el rectángulo normal para restaurar. Dibujar ya al
                ; tamaño final del área de trabajo mientras sigue cubierta.
                DllCall("ShowWindow", "ptr", h, "int", 3)
                if (!DllCall("IsZoomed", "ptr", h) && !DllCall("IsIconic", "ptr", h))
                    DllCall("ShowWindow", "ptr", h, "int", 3)
            } else {
                ; SWP_SHOWWINDOW | NOZORDER | NOMOVE | NOSIZE: se activa todavía tapada,
                ; así Windows no recalcula el marco (borde blanco) después de destaparla.
                ; El primer cuadro se copia antes de entregar el foco.
                if !DllCall("SetWindowPos", "ptr", h, "ptr", 0, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x47)
                    DllCall("ShowWindow", "ptr", h, "int", 5)
            }
            this.PresentaYa()
            try DllCall("dwmapi\DwmFlush")
        } finally {
            this.abriendo := false
            this.Cubre(false), Tema.Dwm(h, 3, !this.animV)
            Critical(antes)
        }
    }
    static PresentaYa() {
        ; RDW_INVALIDATE | RDW_NOERASE | RDW_UPDATENOW | RDW_ALLCHILDREN
        DllCall("RedrawWindow", "ptr", this.hwnd, "ptr", 0, "ptr", 0, "uint", 0x1A1)
        DllCall("GdiFlush")
    }
    static MBorra(w, l, m, h) {
        if !this.Mia(h)
            return
        ; A veces WM_ERASEBKGND se adelanta a WM_WINDOWPOSCHANGED. El DC
        ; pertenece a Windows y puede cubrir solo una parte del cliente.
        if (w && (this.abriendo || this.minimizada))
            this.CopiaPrevia(h, w)
        return 1
    }
    static MPosCambiada(w, l, m, h) {
        if !this.Mia(h)
            return
        if DllCall("IsIconic", "ptr", h)
            this.minimizada := true, this.copiaCompleta := false
        else if (this.minimizada || this.abriendo)
            this.CopiaPrevia(h)
        ; Sin valor entero para que DefWindowProc envíe WM_SIZE y WM_MOVE.
    }
    static CopiaPrevia(h, prestado := 0) {
        if (this.copiaCompleta || this.pintando || !Gfx.g || Tema.falso || this.escUsada != Gfx.esc)
            return false
        if (DllCall("IsIconic", "ptr", h) || !DllCall("IsWindowVisible", "ptr", h))
            return false
        this.Medida(&pw, &ph)
        if (Gfx.w != pw || Gfx.h != ph)
            return false
        dc := prestado ? prestado : DllCall("GetDC", "ptr", h, "ptr")
        if !dc
            return false
        try {
            r := Buffer(16, 0)
            tipo := DllCall("GetClipBox", "ptr", dc, "ptr", r)
            if (tipo < 2)
                return false
            if !DllCall("BitBlt", "ptr", dc, "int", 0, "int", 0, "int", pw, "int", ph, "ptr", Gfx.hdc, "int", 0, "int", 0, "uint", 0xCC0020)
                return false
            DllCall("GdiFlush")
            this.copiaCompleta := tipo = 2 && !NumGet(r, 0, "int64") && NumGet(r, 8, "int") = pw && NumGet(r, 12, "int") = ph
            return true
        } finally {
            if !prestado
                DllCall("ReleaseDC", "ptr", h, "ptr", dc)
        }
    }
    static Estado(n) {                                      ; 6 minimizar · 3 maximizar · 9 restaurar
        this.pop := 0
        DllCall("ShowWindow", "ptr", this.hwnd, "int", n)
        if (n != 6)
            this.Refresca()
    }

    ; ── Teclado ────────────────────────────────────────────────────────
    static MTecla(vk, l, m, h) {
        if !this.Mia(h)
            return
        c := GetKeyState("Ctrl", "P") || GetKeyState("Ctrl"), a := GetKeyState("Alt", "P") || GetKeyState("Alt"), s := GetKeyState("Shift", "P") || GetKeyState("Shift")
        if this.Tecla(vk, c, a, s, l & 0x40000000 != 0)
            return 0
    }
    static Tecla(vk, c, a, s, rep := false) {
        if (this.captura != "")
            return this.TomaAtajo(vk, c, a, s)
        if this.sonando {                                   ; sonando: Enter o Esc la apagan, Espacio la pospone
            if (vk = 0x0D || vk = 0x1B)
                this.Calla()
            else if (vk = 0x20 && !rep)
                this.Calla(this.sonando.tipo = "alarma" ? "posponer" : "mas1")
            return true
        }
        if (this.dlg || this.pop)
            return this.TeclaMenu(vk, c, a, s)
        if this.edi
            return this.TeclaEdi(vk, c, a, s)
        if (vk = 0x7A || this.grande && vk = 0x1B)          ; F11: el reloj en pantalla completa; Esc sale
            return (this.PonGrande(!this.grande), true)
        if this.grande
            return (vk = 0x54 ? this.CambiaTenue() : 0, true)
        if (vk = 0x1B) {
            if (this.vista != "edit")
                this.vista := "edit", this.Refresca()
            return true
        }
        if (c && !a && vk = 0xBC)
            return (this.Ajustes(), true)
        if (c && !a && vk = 0x57)
            return (this.Cierra(), true)
        if (c && !a && vk >= 0x31 && vk <= 0x35)            ; Ctrl+1 … Ctrl+5: las secciones
            return (this.vista := "edit", this.SecFn(this.secs[vk - 0x30][1]).Call(), true)
        if (this.vista != "edit")
            return false
        if (c && !a && vk = 0x4E)                           ; Ctrl+N: agregar
            return (this.sec = "alarmas" ? this.EditaAlarma() : this.sec = "tempo" ? this.EditaTempo() : this.sec = "mundo" ? this.EligeCiudad() : 0, true)
        if (this.sec = "crono" && !c && !rep) {
            switch vk {
                case 0x20, 0x0D: this.CroPlay()
                case 0x56, 0x4C: this.CroVuelta()
                case 0x52: this.CroReini()
                default: return false
            }
            return true
        }
        if (this.sec = "enfoque" && !c && !rep && (vk = 0x20 || vk = 0x0D))
            return (this.EnfPlay(), true)
        return false
    }
    static TeclaEdi(vk, c, a, s) {
        if (vk = 0x1B)
            return (this.CierraEdi(), true)
        if (vk = 0x0D)
            return (this.GuardaEdi(), true)
        if (this.pickF != "" && (vk = 0x26 || vk = 0x28))
            return (this.picks[this.pickF].Call(vk = 0x26 ? 1 : -1), this.Refresca(), true)
        if (vk = 0x09) {                                    ; Tab: de un número al siguiente y al nombre
            L := []
            for id in this.picks
                L.Push(id)
            L.Push(this.edi.campo)
            i := 0
            for id in L
                if (id = this.pickF || id = this.foco)
                    i := A_Index
            n := L[Mod(i + (s ? L.Length - 2 : 0), L.Length) + 1]
            this.pickF := "", this.pickBuf := "", this.foco := ""
            if this.eds.Has(n)
                this.foco := n, this.eds[n].a := 0, this.eds[n].c := StrLen(this.eds[n].t)
            else
                this.pickF := n
            return (this.Refresca(), true)
        }
        if (this.foco != "" && this.eds.Has(this.foco))
            return this.TeclaCampo(vk, c && !a, s)
        return false
    }
    static MLetra(w, l, m, h) {
        if !this.Mia(h)
            return
        if (this.edi && this.pickF != "" && w >= 48 && w <= 57) {          ; escribir el número directamente
            this.pickBuf := SubStr(this.pickBuf Chr(w), -2), this.picks[this.pickF].Call(0, Integer(this.pickBuf))
            if (StrLen(this.pickBuf) >= 2) {                ; dos cifras: pasa al número siguiente
                sig := "", ya := false
                for id in this.picks
                    if ya {
                        sig := id
                        break
                    } else
                        ya := id = this.pickF
                if (sig != "")
                    this.pickF := sig, this.pickBuf := ""
            }
            this.Refresca()
            return 0
        }
        if (this.foco = "" || w < 32 || w = 127 || !this.eds.Has(this.foco) || this.pop)
            return 0
        this.eds[this.foco].Mete(Chr(w)), this.CambioCampo()
        return 0
    }
    static CambioCampo() {
        this.parpadeo := true
        if (this.foco = "cbus")
            this.scr["elige"] := 0
        this.Refresca()
    }
    static TeclaCampo(vk, c, s) {
        e := this.eds[this.foco], n := StrLen(e.t)
        switch vk {
            case 0x25: e.Mueve(e.a != e.c && !s ? Min(e.a, e.c) : c ? this.Palabra(e, -1) : e.c - 1, s)
            case 0x27: e.Mueve(e.a != e.c && !s ? Max(e.a, e.c) : c ? this.Palabra(e, 1) : e.c + 1, s)
            case 0x24: e.Mueve(0, s)
            case 0x23: e.Mueve(n, s)
            case 0x08, 0x2E:
                if (c && e.a = e.c)
                    e.a := this.Palabra(e, vk = 0x08 ? -1 : 1)
                vk = 0x08 ? e.Atras() : e.Supr()
                return (this.CambioCampo(), true)
            case 0x0D:
                if this.dlg
                    return (this.Responde(1), true)
                return false
            default:
                if !c
                    return false
                switch vk {
                    case 0x41: e.a := 0, e.c := n
                    case 0x43, 0x58:
                        if (e.a != e.c) {
                            A_Clipboard := e.Sel
                            if (vk = 0x58)
                                e.Guarda(), e.Quita(), this.CambioCampo()
                        }
                    case 0x56:
                        x := RegExReplace(A_Clipboard, "[\r\n\t]+", " "), e.Mete(SubStr(x, 1, 2000)), this.CambioCampo()
                    case 0x5A: e.Deshace(), this.CambioCampo()
                }
        }
        this.parpadeo := true, this.Refresca()
        return true
    }
    static Palabra(e, d) {
        if (d < 0)
            return RegExMatch(Sano(SubStr(e.t, 1, e.c)), "\S+\s*$", &g) ? g.Pos - 1 : 0
        return RegExMatch(e.t, "\S+\s*", &g, e.c + 1) ? g.Pos + g.Len - 1 : StrLen(e.t)
    }
    static TeclaMenu(vk, c, a, s) {
        if (q := this.pop) {
            n := q.items.Length
            switch vk {
                case 0x1B: this.pop := 0
                case 0x26, 0x28:
                    i := q.cur, d := vk = 0x26 ? -1 : 1
                    loop n {
                        i := i = 0 && d < 0 ? n : Mod(i - 1 + d + n, n) + 1
                        if this.Vale(q.items[i])
                            break
                    }
                    q.cur := i, this.PopVe()
                case 0x0D, 0x20:
                    if (q.cur && this.Vale(q.items[q.cur]))
                        this.PopElige(q.cur)
            }
            this.Refresca()
            return true
        }
        q := this.dlg
        if (vk = 0x09 && q.campos.Length > 1) {
            for x in q.campos
                if (x[1] = q.campo) {
                    q.campo := q.campos[Mod(A_Index, q.campos.Length) + 1][1]
                    break
                }
            e := this.eds[q.campo], e.a := 0, e.c := StrLen(e.t), this.foco := q.campo, this.Refresca()
            return true
        }
        if (vk = 0x1B)
            return (this.Responde(q.bot.Length), true)      ; Esc es siempre el último botón: cancelar
        if (q.campo != "") {
            for x in q.campos                               ; se eligió otro campo con el mouse
                if (x[1] = this.foco)
                    q.campo := x[1]
            this.foco := q.campo
        }
        if (q.campo != "" && vk != 0x09 && vk != 0x0D)
            return this.TeclaCampo(vk, c && !a, s)
        switch vk {
            case 0x0D, 0x20: this.Responde(q.cur)
            case 0x09, 0x27, 0x25: q.cur := Mod(q.cur - 1 + (vk = 0x25 || vk = 0x09 && s ? q.bot.Length - 1 : 1), q.bot.Length) + 1, this.Refresca()
        }
        return !(a && !c)
    }

    ; ── Menús y piezas ─────────────────────────────────────────────────
    static I(t, k, fn, on := 0, si := true) => {t: t, k: k, fn: fn, on: on, si: si}
    static Ajustes(*) {
        this.pop := 0, this.edi := 0, this.foco := "", this.vista := this.vista = "ajus" ? "edit" : "ajus", this.Refresca()
    }
    static Vale(q) => q is Object ? q.si : q != "-"
    static Alto(q) => q is Object ? (q.HasOwnProp("al") ? q.al : 32) : q != "-" ? 32 : 9
    static Menu(id, x, y, L, w := 0, cur := 0, arriba := false) {
        this.Medida(&pw, &ph), H1 := ph / Gfx.esc, W1 := pw / Gfx.esc, an := w, al := 8
        for q in L {
            al += this.Alto(q)
            if q is Object
                an := Max(an, Gfx.Mide(q.t, 13) + (q.k = "" ? 0 : Gfx.Mide(q.k, 12) + 30) + 58)
            else
                an := Max(an, Gfx.Mide(q, 14) + 58)
        }
        an := Min(an, W1 - 16), tot := al, al := Min(al, H1 - 60)
        if arriba
            y := Max(44, y - al)
        else if (y + al > H1 - 8)
            y := id = "ctx" && y - al >= 44 ? y - al : Max(44, H1 - 8 - al)
        this.scr["pop"] := 0, this.lim["pop"] := {x: 0, y: 0, w: 0, h: 0, max: Max(0, tot - al)}
        this.pop := {id: id, x: Max(8, Min(x, W1 - an - 8)), y: y, w: an, h: al, items: L, cur: cur, tot: tot}, this.PopVe()
    }
    static PopAbre(id, x, y, w, h, items, act, fn, *) {
        L := []
        for t in items
            L.Push(this.I(t, "", this.EligeFn(fn, A_Index), A_Index = act))
        this.Medida(&pw, &ph), al := items.Length * 32 + 8, H1 := ph / Gfx.esc
        this.Menu(id, x, y + h + 4 + al > H1 - 8 ? Max(44, y - al - 4) : y + h + 4, L, w, act)
    }
    static EligeFn(fn, i) => () => fn.Call(i)
    static PopVe() {                                        ; mantiene visible la opción marcada
        q := this.pop, y := 0
        if !q.cur
            return
        loop q.cur - 1
            y += this.Alto(q.items[A_Index])
        s := this.scr.Get("pop", 0)
        this.scr["pop"] := Max(0, Min(this.lim["pop"].max, y < s ? y : y + 40 > s + q.h ? y + 40 - q.h : s))
    }
    static PopElige(i) {
        f := this.pop.items[i].fn, this.pop := 0, SetTimer(() => (f.Call(), this.Refresca()), -1)
    }
    static PintaPop(W, H) {
        P := Tema.P, q := this.pop
        this.Hit("pop.fondo", 0, 0, W, H, 0, (*) => this.pop := 0, , (*) => this.pop := 0)
        this.Sombra(q.x, q.y, q.w, q.h)
        this.Hit("pop.caja", q.x, q.y, q.w, q.h)
        s := this.scr.Get("pop", 0), this.lim["pop"] := {x: q.x, y: q.y, w: q.w, h: q.h, max: Max(0, q.tot - q.h)}
        this.Clip(q.x, q.y + 1, q.w, q.h - 2), y := q.y + 4 - s
        for t in q.items {
            al := this.Alto(t)
            if (al = 9)
                Gfx.Linea(q.x + 10, y + 4.5, q.x + q.w - 10, y + 4.5, P.divisor)
            else if (y < q.y + q.h && y + al > q.y) {
                if t.si
                    this.Fondo("pop." A_Index, q.x + 4, y, q.w - 8, al - 1, 5, A_Index = q.cur ? P.sel : 0)
                aw := t.k = "" ? 0 : Gfx.Mide(t.k, 12)
                Gfx.Texto(t.t, q.x + 14, y, q.w - 46 - aw, al - 1, t.HasOwnProp("tam") ? t.tam : 13, t.si ? P.texto : P.texto3 & 0xFFFFFF | 0x55000000, 0, "n", true)
                if aw
                    Gfx.Texto(t.k, q.x + q.w - 14 - aw - (t.on ? 22 : 0), y, aw + 4, al - 1, 12, P.texto3)
                if t.on
                    Gfx.Icono("ok", q.x + q.w - 31, y + (al - 16) / 2, 15, P.acento, 1.6)
                if t.si
                    this.Hit("pop." A_Index, q.x + 4, y, q.w - 8, al - 1, ObjBindMethod(this, "PopElige", A_Index))
            }
            y += al
        }
        this.ClipFin(), this.Barra("pop")
    }
    static Sombra(x, y, w, h) {
        loop 5
            Gfx.Caja(x - A_Index, y - A_Index + 3, w + A_Index * 2, h + A_Index * 2, 8 + A_Index, 0x0C000000)
        Gfx.Caja(x, y, w, h, 8, Tema.P.tarjeta), Gfx.Borde(x, y, w, h, 8, Tema.P.borde)
    }
    static PintaDlg(W, H) {
        P := Tema.P, q := this.dlg, an := Min(440, W - 40), L := q.txt = "" ? [] : this.Parte(Lengua.Lineas(q.txt), an - 48, 13.5)   ; se traduce entero y después se corta
        Gfx.Caja(0, 0, W, H, 0, P.oscuro ? 0x78000000 : 0x40000000), this.Hit("dlg.fondo", 0, 0, W, H)
        al := 128 + L.Length * 20 + (L.Length && q.campos.Length ? 14 : 0), x := (W - an) / 2
        for c in q.campos
            al += c[2] = "" ? 46 : 70
        y := Max(20, (H - al) / 2 - 20)
        this.Sombra(x, y, an, al)
        Gfx.Texto(q.tit, x + 24, y + 18, an - 48, 30, 18, P.texto, 0, "s"), yy := y + 58
        for t in L
            Gfx.TextoC(t, x + 24, yy, an - 44, 20, 13.5, P.texto2), yy += 20
        if (L.Length && q.campos.Length)                    ; aire entre la explicación y el primer campo
            yy += 14
        for c in q.campos {
            if (c[2] != "")
                Gfx.Texto(c[2], x + 24, yy - 4, an - 48, 22, 13.5, P.texto2), yy += 24
            this.Campo(c[1], x + 24, yy, an - 48, 36), yy += 46
        }
        n := q.bot.Length, bw := n = 1 ? 130 : (an - 48 - (n - 1) * 8) / n, bx := n = 1 ? x + an - 154 : x + 24
        for b in q.bot {
            id := "dlg" A_Index, pr := A_Index = 1
            this.Fondo(id, bx, y + al - 54, bw, 34, 6, pr ? P.acento : P.num)
            Gfx.Borde(bx, y + al - 54, bw, 34, 6, A_Index = q.cur && q.campo = "" ? P.texto : P.borde, A_Index = q.cur && q.campo = "" ? 1.6 : 1)
            Gfx.Texto(b[1], bx, y + al - 55, bw, 34, 13.5, pr ? P.enAcento : P.texto, 1, pr ? "s" : "n")
            this.Hit(id, bx, y + al - 54, bw, 34, ObjBindMethod(this, "Responde", A_Index)), bx += bw + 8
        }
    }
    static Siempre() {
        this.fijada := !this.fijada, WinSetAlwaysOnTop(this.fijada, this.hwnd)
        this.Aviso(this.fijada ? "Siempre visible: activado" : "Siempre visible: desactivado")
    }
    static Aviso(t) {
        this.avisoT := t, SetTimer(this.fAviso, StrLen(t) > 60 ? -5500 : -3200), this.Refresca()
    }
    static FinAviso() {
        this.avisoT := "", this.Refresca()
    }
    static Hit(id, x, y, w, h, fn := 0, baja := 0, texto := false, der := 0) {
        if this.clips.Length {
            c := this.clips[-1], x2 := Min(x + w, c[1] + c[3]), y2 := Min(y + h, c[2] + c[4])
            x := Max(x, c[1]), y := Max(y, c[2]), w := x2 - x, h := y2 - y
            if (w <= 0 || h <= 0)
                return
        }
        this.hitsN.Push({id: id, x: x, y: y, w: w, h: h, fn: fn, baja: baja, texto: texto, der: der})
    }
    static Clip(x, y, w, h) {
        if this.clips.Length {
            c := this.clips[-1], x2 := Min(x + w, c[1] + c[3]), y2 := Min(y + h, c[2] + c[4])
            x := Max(x, c[1]), y := Max(y, c[2]), w := Max(0, x2 - x), h := Max(0, y2 - y)
        }
        this.clips.Push([x, y, w, h]), Gfx.Recorte(x, y, w, h)
    }
    static ClipFin() {
        if this.clips.Length
            this.clips.Pop()
        if this.clips.Length
            Gfx.Recorte(this.clips[-1]*)
        else
            Gfx.SinRecorte()
    }
    static Brillo(id) {                                     ; 0..1, transición suave al pasar el mouse
        obj := this.sobre == id, v := this.anim.Get(id, 0)
        if (obj && v < 1)
            v := Min(1, v + (this.animV ? this.dt / 90 : 1)), this.animando := true
        else if (!obj && v > 0)
            v := Max(0, v - (this.animV ? this.dt / 160 : 1)), this.animando := true
        if v
            this.anim[id] := v
        else if this.anim.Has(id)
            this.anim.Delete(id)
        return v
    }
    static Fondo(id, x, y, w, h, r, base := 0) {
        P := Tema.P
        if Gfx.Fuera(x, y, w, h)
            return
        if base
            Gfx.Caja(x, y, w, h, r, base)
        if (this.presion == id && this.sobre == id)
            Gfx.Caja(x, y, w, h, r, P.aprieta)
        else if (v := this.Brillo(id))
            Gfx.Caja(x, y, w, h, r, (Round((P.sobre >> 24) * v) << 24) | (P.sobre & 0xFFFFFF))
    }
    static BIcono(id, x, y, w, h, ic, fn, on := false, tam := 16, r := 6) {
        this.Fondo(id, x, y, w, h, r, on ? Tema.P.sel : 0)
        Gfx.Icono(ic, x + (w - tam) / 2, y + (h - tam) / 2, tam, on ? Tema.P.acento : Tema.P.texto2, 1.35)
        this.Hit(id, x, y, w, h, fn)
    }
    static Campo(id, x, y, w, h, mono := false, mal := false) {
        P := Tema.P, e := this.eds[id], f := this.foco = id
        this.Fondo(id, x, y, w, h, 6, P.campo)
        Gfx.Borde(x, y, w, h, 6, mal ? P.peligro : f ? P.acento : P.borde, f || mal ? 1.4 : 1)
        this.Hit(id, x, y, w, h, 0, ObjBindMethod(this, "CampoBaja", id), true)
        e.Dibuja(x + 11, y, w - 22, h, 15, mono ? "m" : "n", P.texto, false, f)
    }
    static CampoBaja(id, x, y, doble) {
        e := this.eds[id], this.foco := id, this.parpadeo := true
        this.TomaTexto(e, x, doble)
    }
    static TomaTexto(e, x, doble) {
        if doble
            e.a := 0, e.c := StrLen(e.t)
        else
            e.c := e.a := e.PosDe(x), this.arrastre := (mx, my) => e.c := e.PosDe(mx)
    }
    static Combo(id, x, y, w, h, items, act, fn) {          ; lista desplegable
        P := Tema.P, ab := this.pop && this.pop.id = id
        this.Fondo(id, x, y, w, h, 6, P.num), Gfx.Borde(x, y, w, h, 6, ab ? P.texto3 : P.borde)
        Gfx.Texto(act ? items[act] : "", x + 11, y, w - 38, h, 14, P.texto, 0, "n", true)
        Gfx.Icono("combo", x + w - 27, y + (h - 15) / 2, 15, P.texto2, 1.3)
        this.Hit(id, x, y, w, h, 0, ObjBindMethod(this, "PopAbre", id, x, y, w, h, items, act, fn))
    }
    static Barra(k) {                                       ; barra de desplazamiento fina
        r := this.lim[k]
        if (r.max <= 0)
            return
        al := Max(24, r.h * r.h / (r.h + r.max)), y := r.y + 3 + (r.h - 6 - al) * this.scr.Get(k, 0) / r.max
        id := "barra." k, an := this.presion = id || this.sobre = id ? 6 : 3
        Gfx.Caja(r.x + r.w - 4 - an, y, an, al, an / 2, Tema.P.texto3)
        this.Hit(id, r.x + r.w - 14, r.y, 14, r.h, 0, ObjBindMethod(this, "BarraBaja", k, al))
    }
    static BarraBaja(k, al, x, y, doble) {                  ; arrastrar la barra con el mouse
        r := this.lim[k], util := r.h - 6 - al, y0 := r.y + 3 + util * this.scr.Get(k, 0) / r.max
        d := y >= y0 && y <= y0 + al ? y - y0 : al / 2
        mv(mx, my) {
            this.scr[k] := Max(0, Min(r.max, (my - d - r.y - 3) / Max(1, util) * r.max))
        }
        mv(x, y), this.arrastre := mv
    }
    static AbreZona(k, x, y, w, h) {
        this.zona := {x: x, y: y, w: w, h: h}, this.Clip(x, y, w, h)
        mx := this.limV.Has(k) ? this.limV[k].max : 0
        this.scr[k] := Max(0, Min(this.scr.Get(k, 0), mx))
        return y - this.scr[k] + 0.002                      ; así lo que cae justo entre dos píxeles redondea siempre para el mismo lado
    }
    static CierraZona(k, yFin) {
        z := this.zona, tot := Round(yFin - (z.y - this.scr[k]) - 0.002, 3)
        this.ClipFin()
        this.lim[k] := {x: z.x, y: z.y, w: z.w, h: z.h, max: Max(0, tot - z.h), s0: this.scr[k]}
        this.Barra(k)
        if (this.scr[k] > this.lim[k].max)
            this.sigue := true
    }
    static Titulo(t, sub, x, y) {
        Gfx.Texto(t, x, y + 16, 500, 32, 22, Tema.P.texto, 0, "s")
        Gfx.Texto(sub, x, y + 48, 900, 20, 13, Tema.P.texto3)
        return y + 78
    }
    static Ind(L, v, no := 1) {
        for q in L
            if (q = v)
                return A_Index
        return no
    }
    static Llave(id, x, y, on, fn) {
        P := Tema.P
        this.Fondo(id, x, y, 42, 22, 11, on ? P.acento : P.campo)
        if !on
            Gfx.Borde(x, y, 42, 22, 11, P.texto3)
        Gfx.Punto(x + (on ? 31 : 11), y + 11, on ? 7 : 6, on ? P.enAcento : P.texto2)
        this.Hit(id, x - 4, y - 6, 50, 34, fn)
    }
    static PonMotor(i, *) {
        Tema.motor := this.origenes[i], Tema.falla := false, Papel.clave := "", this.AplicaTema()
    }
    static PonTema(k, L, i) {
        Tema.%k% := L[i], this.AplicaTema()
    }
    static PonLetra(i) {
        Gfx.letra := i = 2 ? "Suave" : "Nítido", this.Refresca()
    }
    static PonAc(n) {
        Tema.acento := n, this.AplicaTema()
    }
    static Desliza(id, x, y, w, v, fn) {                    ; control deslizante de 0 a 1
        P := Tema.P, v := Max(0, Min(1, v)), px := x + 7 + (w - 14) * v, enc := this.sobre == id || this.presion == id
        Gfx.Caja(x + 4, y - 2, w - 8, 4, 2, P.texto3 & 0xFFFFFF | 0x60000000), Gfx.Caja(x + 4, y - 2, Max(4, px - x - 4), 4, 2, P.acento)
        Gfx.Punto(px, y, 7.5, P.tarjeta), Gfx.Aro(px, y, 7.5, P.borde, 1), Gfx.Punto(px, y, enc ? 5.4 : 4.4, P.acento)
        this.Hit(id, x - 4, y - 14, w + 8, 28, 0, ObjBindMethod(this, "DeslizaBaja", x, w, fn))
    }
    static DeslizaBaja(x, w, fn, mx, my, doble) {
        mv := (ax, ay) => fn.Call(Max(0, Min(1, (ax - x - 7) / (w - 14))))
        mv.Call(mx, my), this.arrastre := mv
    }
    static VidrioFn(k) => (v) => this.PonVidrio(k, Round(v * 100))
    static PonVidrio(k, v := "") {                          ; v vacío: da vuelta una llave
        if (k = "vidrioWin") {                              ; cambia el motor: se vuelve a aplicar el material
            Tema.vidrioWin := v, this.AplicaTema(), SetTimer(ObjBindMethod(this, "GuardaCfg"), -700)
            return
        }
        if (k = "todo") {                                   ; vuelve a los valores de fábrica
            for cl, d in Tema.vidrioD
                Tema.%cl% := d
            Tema.Arma(), Papel.reg := "", this.Refresca()
        } else if (v = "") {
            Tema.%k% := !Tema.%k%
            if (k = "vivo")
                this.AplicaTema()                           ; cambia si la ventana sale o no en las capturas
            else
                Papel.reg := "", this.Refresca()
        } else if (Tema.%k% != v) {
            Tema.%k% := v, Papel.reg := ""
            if (k = "capa" || k = "tinte" && Tema.UsaWindows())     ; cambian los colores de los fondos
                Tema.Arma()
            this.Refresca()
        }
        SetTimer(ObjBindMethod(this, "GuardaCfg"), -700)
    }
    static Pregunta(tit, txt, bot, campo := "", campos := 0) {
        this.pop := 0, this.dlg := {tit: tit, txt: txt, bot: bot, campo: campo, campos: campos ? campos : campo = "" ? [] : [[campo, ""]], cur: 1}, this.foco := campo, this.parpadeo := true, this.Refresca()
    }
    static PonZoom(i) {
        this.GuardaPos(), this.escala := this.zooms[i], Gfx.esc := this.dpi / 96 * this.escala / 100, this.Ubica(), this.Refresca()
    }
    static BTexto(id, x, y, w, h, t, fn, pr := false, ic := "", si := true) {      ; botón con texto
        P := Tema.P
        this.Fondo(id, x, y, w, h, 6, pr ? P.acento : P.num), Gfx.Borde(x, y, w, h, 6, P.borde), c := pr ? P.enAcento : si ? P.texto : P.texto3
        if (ic != "") {
            an := Gfx.Mide(t, 13.5, pr ? "s" : "n") + 24, Gfx.Icono(ic, x + (w - an) / 2, y + (h - 16) / 2, 16, c, 1.5), Gfx.Texto(t, x + (w - an) / 2 + 23, y - 1, an, h, 13.5, c, 0, pr ? "s" : "n")
        } else
            Gfx.Texto(t, x, y - 1, w, h, 13.5, c, 1, pr ? "s" : "n", true)
        this.Hit(id, x, y, w, h, si ? fn : 0)
    }
    static BRedondo(id, cx, cy, r, ic, fn, pr := false, si := true) {      ; botón redondo con un ícono
        P := Tema.P
        this.Fondo(id, cx - r, cy - r, 2 * r, 2 * r, r, pr ? P.acento : P.num)
        if !pr
            Gfx.Borde(cx - r, cy - r, 2 * r, 2 * r, r, P.borde)
        t := Round(r * 0.82), Gfx.Icono(ic, cx - t / 2 + (ic = "play" ? 1 : 0), cy - t / 2, t, pr ? P.enAcento : si ? P.texto : P.texto3, r > 26 ? 2 : 1.6)
        this.Hit(id, cx - r, cy - r, 2 * r, 2 * r, si ? fn : 0)
    }
    static BIconoB(id, x, y, w, h, ic, fn) {                ; botón chico con ícono, con fondo y borde como los demás
        P := Tema.P
        this.Fondo(id, x, y, w, h, 6, P.num), Gfx.Borde(x, y, w, h, 6, P.borde)
        Gfx.Icono(ic, x + (w - 16) / 2 + (ic = "play" ? 1 : 0), y + (h - 16) / 2, 16, P.texto, 1.6), this.Hit(id, x, y, w, h, fn)
    }
    static Arco(cx, cy, r, frac, c, t) {                    ; desde arriba, en el sentido del reloj
        if (frac <= 0 || Gfx.Fuera(cx - r - t, cy - r - t, 2 * (r + t), 2 * (r + t)))
            return
        DllCall("gdiplus\GdipDrawArc", "ptr", Gfx.g, "ptr", Gfx.Lapiz(c, t), "float", cx - r, "float", cy - r, "float", 2 * r, "float", 2 * r, "float", -90, "float", Min(1, frac) * 359.99)
    }
    static Tarjeta(x, y, w, h, id := "") {
        P := Tema.P
        if (id != "")
            this.Fondo(id, x, y, w, h, 8, P.fun)
        else
            Gfx.Caja(x, y, w, h, 8, P.fun)
        Gfx.Borde(x, y, w, h, 8, P.borde)
    }
    static Vacio(ic, t, sub, y, W, H) {                     ; una sección sin nada todavía
        P := Tema.P, cy := y + (H - y) / 2 - 40
        Gfx.Icono(ic, W / 2 - 24, cy - 40, 48, P.texto3, 1.5)
        Gfx.Texto(t, 20, cy + 18, W - 40, 28, 17, P.texto, 1, "s"), Gfx.Texto(sub, 40, cy + 48, W - 80, 22, 13, P.texto3, 1, "n", true)
    }

    ; ── Dibujo ─────────────────────────────────────────────────────────
    static secs := [["alarmas", "Alarmas", "alarma"], ["tempo", "Temporizador", "arena"], ["crono", "Cronómetro", "crono"], ["mundo", "Reloj mundial", "mundo"], ["enfoque", "Enfoque", "foco"]]
    static SecFn(s) => () => (this.sec := s, this.vista := "edit", this.edi := 0, this.foco := "", this.GuardaCfg(), this.CroTimer(), this.Refresca())
    static Pinta(W, H, zona := 0) {
        P := Tema.P, this.hitsN := [], this.clips := [], this.limV := this.lim, this.zonaAct := zona
        if !zona
            this.lim := Map(), this.vivos := [], this.picks := Map(), this.firmaV := this.Firma()
        Gfx.Zona(zona)
        if zona
            this.Clip(zona*)
        DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", Gfx.g, "int", Gfx.Suavizado())
        Gfx.Limpia(Tema.opaco ? (P.fondo | 0xFF000000) : P.fondo)
        if this.grande {                                    ; el reloj en pantalla completa: solo la hora
            this.VGrande(W, H)
            if this.dlg
                this.PintaDlg(W, H)
            if this.sonando
                this.PintaSuena(W, H)
            return this.FinPinta(zona)
        }
        vidrio := Tema.material = "HyperGlass" && !Tema.opaco
        if vidrio
            Gfx.Degrade(0, 0, W, 130, 0, P.oscuro ? 0x20FFFFFF : 0x50FFFFFF, 0x00FFFFFF)
        Gfx.Icono("alarma", 14, 10, 18, P.acento, 1.5), Gfx.Texto(this.nombre, 42, 4, 220, 34, 13, P.texto, 0, "n")
        x := W - 44
        if (v := this.Brillo("w.cerrar"))
            Gfx.Caja(x, 0, 44, 34, 0, (Round(v * 255) << 24) | 0xC42B1C)
        Gfx.Icono("cerrar", x + 15, 10, 14, v > 0.5 ? 0xFFFFFFFF : P.texto, 1.1), this.Hit("w.cerrar", x, 0, 44, 34, () => this.Cierra())
        this.Fondo("w.min", x - 44, 0, 44, 34, 0), Gfx.Icono("min", x - 29, 10, 14, P.texto, 1.1), this.Hit("w.min", x - 44, 0, 44, 34, () => this.Estado(6))
        this.BIcono("b.ajus", W - 130, 2, 36, 30, "ajus", () => this.Ajustes(), this.vista = "ajus")
        this.BIcono("b.gran", W - 170, 2, 36, 30, "pantalla", () => this.PonGrande(true))
        Actualiza.Arriba(W - 178, 4, true)
        if (Actualiza.est = "hay")
            Gfx.Punto(W - 99, 8, 4, P.acento)
        if (this.vista = "ajus")
            this.VAjus(0, 42, W, H - 42)
        else {
            this.Pestanas(W)
            switch this.sec {
                case "alarmas": this.VAlarmas(W, H)
                case "tempo": this.VTempo(W, H)
                case "crono": this.VCrono(W, H)
                case "mundo": this.VMundo(W, H)
                case "enfoque": this.VEnfoque(W, H)
            }
        }
        if vidrio
            Gfx.Borde(0, 0, W, H, 8, P.oscuro ? 0x38FFFFFF : 0x90FFFFFF, 1.2)
        else if !Tema.opaco
            Gfx.Borde(0, 0, W, H, 8, P.borde)
        if this.edi
            this.PintaEdi(W, H)
        if (this.avisoT != "") {
            an := Min(W - 40, Gfx.Mide(this.avisoT, 13) + 36), x := (W - an) / 2, y := H - 64
            this.Sombra(x, y, an, 34), Gfx.Texto(this.avisoT, x + 12, y - 1, an - 24, 34, 13, P.texto, 1, "n", true)
        }
        if this.dlg
            this.PintaDlg(W, H)
        if this.sonando
            this.PintaSuena(W, H)
        if this.pop
            this.PintaPop(W, H)
        this.FinPinta(zona)
    }
    static FinPinta(zona) {
        if zona
            this.ClipFin(), Gfx.Zona()
        else {
            this.hits := this.hitsN, this.rects := Map()
            for q in this.hits
                this.rects[q.id] := [q.x, q.y, q.w, q.h]
            viejos := []
            for id in this.anim
                if !this.rects.Has(id)
                    viejos.Push(id)
            for id in viejos
                this.anim.Delete(id)
        }
    }
    static Pestanas(W) {
        P := Tema.P, x := 14, y := 46
        for q in this.secs {
            an := Gfx.Mide(q[2], 13.5, "s") + 50, on := this.sec = q[1], id := "p." q[1]
            this.Fondo(id, x, y, an, 36, 7, on ? P.sel : 0)
            Gfx.Icono(q[3], x + 13, y + 9, 18, on ? P.acento : P.texto2, 1.5)
            Gfx.Texto(q[2], x + 38, y - 1, an - 40, 36, 13.5, on ? P.texto : P.texto2, 0, on ? "s" : "n")
            this.Hit(id, x, y, an, 36, this.SecFn(q[1])), x += an + 4
        }
    }
    static Botones(x, y, an, L) {                           ; la fila de botones de abajo de un panel
        n := 0
        for b in L
            n += b ? 1 : 0
        bw := (an - 48 - (n - 1) * 8) / n, bx := x + 24
        for b in L
            if b
                this.BTexto("pb" A_Index, bx, y, bw, 36, b[1], b[2], b.Length > 2 && b[3]), bx += bw + 8
    }

    ; ── Alarmas ────────────────────────────────────────────────────────
    static VAlarmas(W, H) {
        P := Tema.P, y := 98, x := 20, cw := W - 40
        if (pr := this.LaProxima())
            this.Vivo("prox", x, y, cw - 210, 26), Gfx.TextoC(this.ProxT(pr), x + 2, y, cw - 210, 26, 13.5, P.texto2, 0, "n", true)
        else if this.alas.Length
            Gfx.Texto("No hay ninguna alarma prendida", x + 2, y, cw - 210, 26, 13.5, P.texto3)
        this.BTexto("a.nueva", W - 20 - 190, y - 5, 190, 36, "Agregar alarma", () => this.EditaAlarma(), true, "mas")
        y += 44
        if !this.alas.Length
            return this.Vacio("alarma", "Todavía no hay alarmas", "Tocá «Agregar alarma» para crear la primera.", y, W, H)
        yy := this.AbreZona("alas", 8, y, W - 16, H - y - 8), gap := 12, aw := (cw - gap) / 2, ah := 126
        for a in this.alas
            this.TarjAlarma(a, x + Mod(A_Index - 1, 2) * (aw + gap), yy + ((A_Index - 1) // 2) * (ah + gap), aw, ah)
        this.CierraZona("alas", yy + Ceil(this.alas.Length / 2) * (ah + gap))
    }
    static TarjAlarma(a, x, y, w, h) {
        P := Tema.P, id := "al" a.id, on := a.on, c := on ? P.texto : P.texto3
        this.Vivo(id "v", x + 16, y + h - 34, w - 32, 24)
        this.Tarjeta(x, y, w, h, id), this.Hit(id, x, y, w, h, () => this.EditaAlarma(a), , , this.MenuAl(a))
        ht := this.HoraT(a.h, a.m), tw := Gfx.MideC(ht, 34, "d")
        Gfx.TextoC(ht, x + 16, y + 6, tw + 6, 50, 34, c, 0, "d")
        if !this.h24
            Gfx.Texto(this.AmPm(a.h), x + 22 + tw, y + 26, 60, 24, 13, P.texto3)
        Gfx.TextoC(a.nom = "" ? Tr("Alarma") : a.nom, x + 18, y + 56, w - 96, 22, 14, c, 0, "s", true)
        if (a.dias = "0000000")
            Gfx.Texto("Solo una vez", x + 18, y + 84, 160, 24, 12.5, P.texto3)
        else
            loop 7 {
                si := SubStr(a.dias, A_Index, 1) = "1", dx := x + 18 + (A_Index - 1) * 25
                if si
                    Gfx.Caja(dx, y + 85, 22, 22, 11, on ? P.acento : P.texto3 & 0xFFFFFF | 0x50000000)
                Gfx.TextoC(this.Letra(A_Index), dx, y + 85, 22, 22, 11, si ? (on ? P.enAcento : P.texto) : P.texto3, 1, "s")
            }
        sub := a.pos != "" ? Tr("Pospuesta hasta las") " " this.HoraT(SubStr(a.pos, 9, 2) + 0, SubStr(a.pos, 11, 2) + 0) : on ? Tr(this.FaltaT(this.ProximaDe(a))) : Tr("Apagada")
        Gfx.TextoC(sub, x + 200, y + h - 34, w - 216, 24, 12.5, a.pos != "" ? P.acento : P.texto3, 2, "n", true)
        this.Llave(id "o", x + w - 62, y + 18, on, this.PrendeFn(a))
    }
    static PrendeFn(a) => () => (a.on := !a.on, a.pos := "", this.GuardaDatos(), a.on ? this.Aviso(this.FaltaT(this.ProximaDe(a))) : 0, this.Refresca())
    static MenuAl(a) => () => this.Menu("ctx", this.mx, this.my, [this.I("Cambiar", "", () => this.EditaAlarma(a)), this.I(a.on ? "Apagar" : "Prender", "", this.PrendeFn(a))
        , this.I("Duplicar", "", () => this.Duplica(a)), "-", this.I("Borrar", "", () => this.BorraAlarma(a))])
    static EditaAlarma(a := 0) {
        this.pop := 0, this.vista := "edit", this.eds["anom"].Pon(a ? a.nom : ""), this.eds["anom"].undo := []
        this.edi := {tipo: "alarma", a: a, h: a ? a.h : Mod(A_Hour + 1, 24), m: a ? a.m : 0, dias: a ? a.dias : "0000000", son: a ? a.son : this.sonidoDef, pospone: a ? a.pospone : 10, campo: "anom"}
        this.foco := "", this.pickF := "pk.h", this.pickBuf := "", this.Refresca()
    }
    static PonHora(d, v := "") {
        e := this.edi
        if (v = "")
            e.h := Mod(e.h + d + 24, 24)
        else if this.h24
            e.h := Min(23, v)
        else
            e.h := Mod(Max(1, Min(12, v)), 12) + (e.h >= 12 ? 12 : 0)
    }
    static GuardaAlarma() {
        e := this.edi, a := e.a
        if !a
            a := {id: this.sigId++, pos: ""}, this.alas.Push(a)
        a.h := e.h, a.m := e.m, a.nom := this.Limpio(this.eds["anom"].t), a.dias := e.dias, a.son := e.son, a.pospone := e.pospone, a.on := true, a.pos := ""
        L := this.alas, i := 2                              ; ordenadas por hora
        while i <= L.Length {
            j := i
            while (j > 1 && L[j - 1].h * 60 + L[j - 1].m > L[j].h * 60 + L[j].m)
                t := L[j], L[j] := L[j - 1], L[j - 1] := t, j--
            i++
        }
        this.CierraEdi(), this.GuardaDatos(), this.Aviso(this.FaltaT(this.ProximaDe(a)))
    }
    static Duplica(a) {
        n := {id: this.sigId++, h: a.h, m: a.m, nom: a.nom, dias: a.dias, on: false, son: a.son, pospone: a.pospone, pos: ""}
        for x in this.alas
            if (x = a) {
                this.alas.InsertAt(A_Index + 1, n)
                break
            }
        this.GuardaDatos(), this.EditaAlarma(n)
    }
    static BorraAlarma(a) {
        this.Pregunta("¿Borrar esta alarma?", this.HoraT(a.h, a.m) (this.h24 ? "" : " " Tr(this.AmPm(a.h))) (a.nom = "" ? "" : " · " a.nom), [["Borrar", () => this.BorraAlarma1(a)], ["Cancelar", 0]])
    }
    static BorraAlarma1(a) {
        for x in this.alas
            if (x = a) {
                this.alas.RemoveAt(A_Index)
                break
            }
        this.CierraEdi(), this.GuardaDatos()
    }
    static posL := ["No posponer", "5 minutos", "10 minutos", "15 minutos", "20 minutos", "30 minutos"], posV := [0, 5, 10, 15, 20, 30]
    static EligeSon(i, dest := "edi") {
        actual := dest = "edi" ? this.edi.son : this.sonidoDef, n := this.ListaSon(actual).Length
        if (i = n)
            return SetTimer(() => this.SonArchivo(dest), -1)
        if (i <= this.sonidos.Length)
            v := this.sonidos[i][1]
        else
            return
        if (dest = "edi")
            this.edi.son := v
        else
            this.sonidoDef := v, this.GuardaCfg()
        this.Prueba(v)
    }
    static SonArchivo(dest) {
        this.gui.Opt("+OwnDialogs"), r := FileSelect(3, A_WinDir "\Media", Tr("Elegí un sonido"), Tr("Sonidos (*.wav)"))
        if (r = "")
            return
        if (dest = "edi" && this.edi)
            this.edi.son := r
        else if (dest != "edi")
            this.sonidoDef := r, this.GuardaCfg()
        this.Prueba(r)
    }

    ; ── Temporizador ───────────────────────────────────────────────────
    static NomTempo(x) => x.nom != "" ? x.nom : this.DurLarga(x.dur)
    static VTempo(W, H) {
        P := Tema.P, y := 98, n := 0
        for x in this.temps
            n += x.corre
        Gfx.Texto(n = 0 ? "Siguen contando aunque cierres la ventana" : n = 1 ? "1 temporizador en marcha" : n " temporizadores en marcha", 22, y, W - 260, 26, 13.5, P.texto2, 0, "n", true)
        this.BTexto("t.nuevo", W - 20 - 220, y - 5, 220, 36, "Agregar temporizador", () => this.EditaTempo(), true, "mas")
        y += 44
        if !this.temps.Length
            return this.Vacio("arena", "Todavía no hay temporizadores", "Tocá «Agregar temporizador» para crear uno.", y, W, H)
        yy := this.AbreZona("temps", 8, y, W - 16, H - y - 8), gap := 12, tw := (W - 40 - 2 * gap) / 3, th := 262
        for x in this.temps
            this.TarjTempo(x, 20 + Mod(A_Index - 1, 3) * (tw + gap), yy + ((A_Index - 1) // 3) * (th + gap), tw, th)
        this.CierraZona("temps", yy + Ceil(this.temps.Length / 3) * (th + gap))
    }
    static TarjTempo(tm, bx0, by0, w, h) {
        P := Tema.P, id := "tm" tm.id, ms := this.Ahora(), rest := tm.corre ? tm.fin - ms : tm.rest, cx := bx0 + w / 2, cy := by0 + 100, r := 58
        if tm.corre
            this.Vivo(id "v", cx - r - 6, cy - r - 6, 2 * r + 12, 2 * r + 12)
        this.Tarjeta(bx0, by0, w, h, id), this.Hit(id, bx0, by0, w, h, () => this.EditaTempo(tm), , , this.MenuTm(tm))
        Gfx.TextoC(this.NomTempo(tm), bx0 + 16, by0 + 10, w - 60, 24, 14, P.texto, 0, "s", true)
        this.BIcono(id "x", bx0 + w - 42, by0 + 8, 32, 28, "cerrar", () => this.BorraTempo(tm), false, 12)
        quieto := !tm.corre && tm.rest = tm.dur
        Gfx.Aro(cx, cy, r, P.texto3 & 0xFFFFFF | 0x38000000, 6)
        if !quieto
            this.Arco(cx, cy, r, rest / tm.dur, tm.corre ? P.acento : P.texto2, 6)
        t := this.DurArriba(rest), Gfx.TextoC(t, cx - r, cy - 26, 2 * r, 44, StrLen(t) > 5 ? 24 : 30, P.texto, 1, "d")
        if !quieto
            Gfx.TextoC(this.Dur(tm.dur), cx - r, cy + 16, 2 * r, 20, 12, P.texto3, 1)
        for q in [[60000, "+1 min"], [300000, "+5 min"], [600000, "+10 min"]]          ; sumar tiempo sin parar
            this.Chip(id "m" A_Index, cx - 98 + (A_Index - 1) * 68, by0 + 168, 60, q[2], this.MasFn(tm, q[1]))
        by := by0 + h - 34
        this.BRedondo(id "r", cx - 54, by, 18, "reini", () => this.TempoReini(tm), false, tm.corre || tm.rest != tm.dur)
        this.BRedondo(id "p", cx, by, 24, tm.corre ? "pausa" : "play", () => this.TempoPlay(tm), true)
        this.BRedondo(id "f", cx + 54, by, 18, "flota", () => Flota.Abre("t" tm.id))
    }
    static Chip(id, x, y, w, t, fn) {                       ; botón chiquito redondeado con texto
        P := Tema.P
        this.Fondo(id, x, y, w, 24, 12, P.num), Gfx.Borde(x, y, w, 24, 12, P.borde), Gfx.TextoC(t, x, y - 1, w, 24, 12, P.texto2, 1), this.Hit(id, x, y, w, 24, fn)
    }
    static MasFn(tm, ms) => () => this.TempoMas(tm, ms)
    static TempoMas(tm, ms) {                               ; suma tiempo: si está corriendo, sigue
        if tm.corre
            tm.fin += ms
        else
            tm.rest := Max(0, tm.rest) + ms
        this.GuardaDatos(), this.Refresca()
        if Flota.que
            Flota.Pinta()
    }
    static MenuTm(x) => () => this.Menu("ctx", this.mx, this.my, [this.I("Cambiar", "", () => this.EditaTempo(x)), this.I("Mostrar en una ventanita", "", () => Flota.Abre("t" x.id))
        , this.I("Reiniciar", "", () => this.TempoReini(x)), "-", this.I("Borrar", "", () => this.BorraTempo(x))])
    static TempoPlay(x) {
        ms := this.Ahora()
        if x.corre
            x.rest := Max(0, x.fin - ms), x.corre := false
        else {
            if (x.rest <= 0)
                x.rest := x.dur
            x.fin := ms + x.rest, x.corre := true
        }
        this.GuardaDatos(), this.Refresca()
        if Flota.que
            Flota.Pinta()
    }
    static TempoReini(x) {
        x.corre := false, x.rest := x.dur, this.GuardaDatos(), this.Refresca()
        if Flota.que
            Flota.Pinta()
    }
    static EditaTempo(x := 0) {
        this.pop := 0, this.vista := "edit", this.eds["tnom"].Pon(x ? x.nom : ""), this.eds["tnom"].undo := [], s := x ? x.dur // 1000 : 300
        this.edi := {tipo: "tempo", x: x, h: s // 3600, m: Mod(s // 60, 60), s: Mod(s, 60), campo: "tnom"}
        this.foco := "", this.pickF := "pk.m", this.pickBuf := "", this.Refresca()
    }
    static GuardaTempo() {
        e := this.edi, d := ((e.h * 60 + e.m) * 60 + e.s) * 1000
        if (d < 1000)
            return this.Aviso("Elegí cuánto tiempo tiene que contar")
        if (x := e.x) {
            if (x.dur != d && !x.corre)
                x.rest := d
            x.dur := d, x.nom := this.Limpio(this.eds["tnom"].t)
        } else
            this.temps.Push({id: this.sigId++, nom: this.Limpio(this.eds["tnom"].t), dur: d, rest: d, corre: false, fin: 0})
        this.CierraEdi(), this.GuardaDatos()
    }
    static BorraTempo(x) {
        for t in this.temps
            if (t = x) {
                this.temps.RemoveAt(A_Index)
                break
            }
        if (Flota.que = "t" x.id)
            Flota.Cierra()
        this.CierraEdi(), this.GuardaDatos(), this.Aviso("Se borró el temporizador «" this.NomTempo(x) "»")
    }

    ; ── Cronómetro ─────────────────────────────────────────────────────
    static CroTotal() => this.cro.acum + (this.cro.corre ? this.Ahora() - this.cro.t0 : 0)
    static VCrono(W, H) {
        P := Tema.P, c := this.cro, t := this.CroTotal(), n := c.vueltas.Length, cy := 182
        this.Vivo("c.dig", 20, cy - 56, W - 40, 136)
        Gfx.TextoC(this.Dur(t, true), 20, cy - 56, W - 40, 104, 68, P.texto, 1, "d")
        if n
            Gfx.TextoC(Tr("Vuelta") " " (n + 1) "   " this.Dur(t - c.vueltas[n], true), 20, cy + 50, W - 40, 26, 14, P.texto3, 1)
        this.BIcono("c.fl", W - 60, 96, 40, 34, "flota", () => Flota.Abre("crono"))
        by := cy + 128
        this.BRedondo("c.re", W / 2 - 88, by, 25, "reini", () => this.CroReini(), false, t > 0)
        this.BRedondo("c.pp", W / 2, by, 34, c.corre ? "pausa" : "play", () => this.CroPlay(), true)
        this.BRedondo("c.vu", W / 2 + 88, by, 25, "bandera", () => this.CroVuelta(), false, c.corre)
        y := by + 54
        if !n {
            Gfx.Texto(t ? "Tocá la bandera para marcar una vuelta" : "Espacio para empezar · V para marcar una vuelta · R para reiniciar", 20, y + 10, W - 40, 22, 13, P.texto3, 1)
            return
        }
        cw := (W - 80) / 3
        for q in [["Vuelta", 0], ["Tiempo de vuelta", 1], ["Total", 2]]
            Gfx.Texto(q[1], 40 + q[2] * cw, y, cw, 22, 12.5, P.texto3, q[2] ? 2 : 0, "s")
        Gfx.Linea(30, y + 27.5, W - 30, y + 27.5, P.divisor)
        mejor := 0, peor := 0, mn := 1e15, mx := -1
        loop n {                                            ; la vuelta más rápida y la más lenta
            d := c.vueltas[A_Index] - (A_Index > 1 ? c.vueltas[A_Index - 1] : 0)
            if (d < mn)
                mn := d, mejor := A_Index
            if (d > mx)
                mx := d, peor := A_Index
        }
        yy := this.AbreZona("vueltas", 8, y + 32, W - 16, H - y - 40)
        loop n {
            i := n + 1 - A_Index, d := c.vueltas[i] - (i > 1 ? c.vueltas[i - 1] : 0), ry := yy + (A_Index - 1) * 36
            col := n > 1 && i = mejor ? (P.oscuro ? 0xFF5FD39A : 0xFF1F9D62) : n > 1 && i = peor ? P.peligro : P.texto
            Gfx.TextoC(Tr("Vuelta") " " i, 40, ry, cw, 36, 14, col)
            if (n > 1 && (i = mejor || i = peor))
                Gfx.Texto(i = mejor ? "la más rápida" : "la más lenta", 40 + Gfx.MideC(Tr("Vuelta") " " i, 14) + 14, ry + 1, cw, 36, 12, col)
            Gfx.TextoC(this.Dur(d, true), 40 + cw, ry, cw, 36, 14, col, 2, "d")
            Gfx.TextoC(this.Dur(c.vueltas[i], true), 40 + 2 * cw, ry, cw, 36, 14, P.texto2, 2, "d")
        }
        this.CierraZona("vueltas", yy + n * 36)
    }
    static CroPlay() {
        c := this.cro, ms := this.Ahora()
        if c.corre
            c.acum += ms - c.t0, c.corre := false
        else
            c.t0 := ms, c.corre := true
        this.GuardaDatos(), this.CroTimer(), this.Refresca()
        if (Flota.que = "crono")
            Flota.Pinta()
    }
    static CroVuelta() {
        if this.cro.corre
            this.cro.vueltas.Push(this.CroTotal()), this.GuardaDatos(), this.Refresca()
    }
    static CroReini() {
        c := this.cro, c.corre := false, c.acum := 0, c.vueltas := [], this.scr["vueltas"] := 0
        this.GuardaDatos(), this.CroTimer(), this.Refresca()
        if (Flota.que = "crono")
            Flota.Pinta()
    }
    static CroTimer() {                                     ; las centésimas se redibujan seguido solo si se ven
        v := this.cro.corre && (this.visible && this.sec = "crono" && this.vista = "edit" || Flota.que = "crono")
        SetTimer(this.fCro, v ? 40 : 0)
    }
    static CroPulso(*) {
        if (this.visible && this.sec = "crono" && !DllCall("IsIconic", "ptr", this.hwnd))
            this.Firma() != this.firmaV ? this.Refresca() : this.RefrescaIds("c.dig")
        if (Flota.que = "crono")
            Flota.Pinta()
    }

    ; ── Reloj mundial ──────────────────────────────────────────────────
    static lugares := [["Buenos Aires", "Argentina Standard Time"], ["Córdoba", "Argentina Standard Time"], ["Montevideo", "Montevideo Standard Time"], ["Santiago de Chile", "Pacific SA Standard Time"]
        , ["Asunción", "Paraguay Standard Time"], ["São Paulo", "E. South America Standard Time"], ["Río de Janeiro", "E. South America Standard Time"], ["La Paz", "SA Western Standard Time"]
        , ["Lima", "SA Pacific Standard Time"], ["Bogotá", "SA Pacific Standard Time"], ["Quito", "SA Pacific Standard Time"], ["Panamá", "SA Pacific Standard Time"], ["Caracas", "Venezuela Standard Time"]
        , ["Santo Domingo", "SA Western Standard Time"], ["San Juan", "SA Western Standard Time"], ["La Habana", "Cuba Standard Time"], ["Ciudad de México", "Central Standard Time (Mexico)"]
        , ["Guadalajara", "Central Standard Time (Mexico)"], ["Monterrey", "Central Standard Time (Mexico)"], ["Tijuana", "Pacific Standard Time (Mexico)"], ["Guatemala", "Central America Standard Time"]
        , ["San José de Costa Rica", "Central America Standard Time"], ["San Salvador", "Central America Standard Time"], ["Tegucigalpa", "Central America Standard Time"], ["Managua", "Central America Standard Time"]
        , ["Nueva York", "Eastern Standard Time"], ["Miami", "Eastern Standard Time"], ["Washington", "Eastern Standard Time"], ["Toronto", "Eastern Standard Time"], ["Chicago", "Central Standard Time"]
        , ["Houston", "Central Standard Time"], ["Denver", "Mountain Standard Time"], ["Phoenix", "US Mountain Standard Time"], ["Los Ángeles", "Pacific Standard Time"], ["San Francisco", "Pacific Standard Time"]
        , ["Vancouver", "Pacific Standard Time"], ["Anchorage", "Alaskan Standard Time"], ["Honolulu", "Hawaiian Standard Time"], ["Reikiavik", "Greenwich Standard Time"], ["Londres", "GMT Standard Time"]
        , ["Dublín", "GMT Standard Time"], ["Lisboa", "GMT Standard Time"], ["Madrid", "Romance Standard Time"], ["Barcelona", "Romance Standard Time"], ["París", "Romance Standard Time"]
        , ["Bruselas", "Romance Standard Time"], ["Ámsterdam", "W. Europe Standard Time"], ["Berlín", "W. Europe Standard Time"], ["Roma", "W. Europe Standard Time"], ["Zúrich", "W. Europe Standard Time"]
        , ["Viena", "W. Europe Standard Time"], ["Estocolmo", "W. Europe Standard Time"], ["Varsovia", "Central European Standard Time"], ["Praga", "Central Europe Standard Time"]
        , ["Atenas", "GTB Standard Time"], ["Bucarest", "GTB Standard Time"], ["Helsinki", "FLE Standard Time"], ["Kiev", "FLE Standard Time"], ["Estambul", "Turkey Standard Time"]
        , ["Moscú", "Russian Standard Time"], ["El Cairo", "Egypt Standard Time"], ["Lagos", "W. Central Africa Standard Time"], ["Nairobi", "E. Africa Standard Time"], ["Johannesburgo", "South Africa Standard Time"]
        , ["Tel Aviv", "Israel Standard Time"], ["Riad", "Arab Standard Time"], ["Dubái", "Arabian Standard Time"], ["Teherán", "Iran Standard Time"], ["Karachi", "Pakistan Standard Time"]
        , ["Nueva Delhi", "India Standard Time"], ["Bombay", "India Standard Time"], ["Daca", "Bangladesh Standard Time"], ["Bangkok", "SE Asia Standard Time"], ["Yakarta", "SE Asia Standard Time"]
        , ["Singapur", "Singapore Standard Time"], ["Kuala Lumpur", "Singapore Standard Time"], ["Manila", "Singapore Standard Time"], ["Hong Kong", "China Standard Time"], ["Pekín", "China Standard Time"]
        , ["Shanghái", "China Standard Time"], ["Taipéi", "Taipei Standard Time"], ["Seúl", "Korea Standard Time"], ["Tokio", "Tokyo Standard Time"], ["Perth", "W. Australia Standard Time"]
        , ["Sídney", "AUS Eastern Standard Time"], ["Melbourne", "AUS Eastern Standard Time"], ["Auckland", "New Zealand Standard Time"], ["UTC", "UTC"]]
    static tzs := Map()
    static HoraEn(zona) {                                   ; la hora local de una zona horaria de Windows: AAAAMMDDHHMMSS
        if !this.tzs.Has(zona)
            this.tzs[zona] := this.BuscaTZ(zona)
        if !(b := this.tzs[zona])
            return ""
        u := Buffer(16, 0), l := Buffer(16, 0), DllCall("GetSystemTime", "ptr", u), ok := false
        try ok := DllCall("SystemTimeToTzSpecificLocalTimeEx", "ptr", b, "ptr", u, "ptr", l) && NumGet(l, 0, "ushort") > 1601
        if !ok                                              ; Windows viejo: con la regla fija de la zona
            try ok := DllCall("SystemTimeToTzSpecificLocalTime", "ptr", b, "ptr", u, "ptr", l) && NumGet(l, 0, "ushort") > 1601
        if !ok
            return ""
        return Format("{:04}{:02}{:02}{:02}{:02}{:02}", NumGet(l, 0, "ushort"), NumGet(l, 2, "ushort"), NumGet(l, 6, "ushort"), NumGet(l, 8, "ushort"), NumGet(l, 10, "ushort"), NumGet(l, 12, "ushort"))
    }
    static todasTZ := ""
    static BuscaTZ(zona) {
        if !this.todasTZ {                                  ; la lista de Windows se lee una sola vez: leerla por cada ciudad trababa la lista
            this.todasTZ := Map(), i := 0
            try loop 400 {
                b := Buffer(432, 0)
                if DllCall("advapi32\EnumDynamicTimeZoneInformation", "uint", i++, "ptr", b, "uint")
                    break
                this.todasTZ[StrGet(b.Ptr + 172, 128, "UTF-16")] := b
            }
        }
        if this.todasTZ.Has(zona)
            return this.todasTZ[zona]
        try {                                               ; si no, la regla del registro
            t := RegRead("HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Time Zones\" zona, "TZI")
            if (StrLen(t) < 88)
                return 0
            r := Buffer(44)
            loop 44
                NumPut("uchar", Integer("0x" SubStr(t, A_Index * 2 - 1, 2)), r, A_Index - 1)
            b := Buffer(432, 0), NumPut("int", NumGet(r, 0, "int"), b, 0), NumPut("int", NumGet(r, 4, "int"), b, 84), NumPut("int", NumGet(r, 8, "int"), b, 168)
            DllCall("RtlMoveMemory", "ptr", b.Ptr + 68, "ptr", r.Ptr + 12, "uptr", 16), DllCall("RtlMoveMemory", "ptr", b.Ptr + 152, "ptr", r.Ptr + 28, "uptr", 16)
            StrPut(zona, b.Ptr + 172, 128, "UTF-16"), NumPut("uchar", 1, b, 428)
            return b
        }
        return 0
    }
    static VMundo(W, H) {
        P := Tema.P, x := 20, y := 96, cw := W - 40, hh := A_Hour + 0, mm := A_Min + 0, ss := A_Sec + 0
        this.Vivo("m.loc", x + 6, y + 6, cw - 12, 140)
        this.Tarjeta(x, y, cw, 150)
        this.Agujas(x + 80, y + 75, 56, hh, mm, ss)
        t := this.HoraT(hh, mm, ss), tw := Gfx.MideC(t, 50, "d")
        Gfx.TextoC(t, x + 164, y + 16, tw + 8, 70, 50, P.texto, 0, "d")
        if !this.h24
            Gfx.Texto(this.AmPm(hh), x + 172 + tw, y + 50, 70, 26, 15, P.texto3)
        Gfx.TextoC(this.FechaT(A_Now), x + 166, y + 88, cw - 186, 24, 14.5, P.texto2, 0, "n", true)
        Gfx.Texto("La hora de esta PC", x + 166, y + 112, cw - 186, 20, 12.5, P.texto3)
        y += 166
        Gfx.Texto("Otras ciudades", x + 2, y, 300, 30, 15, P.texto, 0, "s")
        this.BTexto("m.nueva", W - 20 - 190, y - 3, 190, 36, "Agregar ciudad", () => this.EligeCiudad(), false, "mas")
        y += 44
        if !this.ciudades.Length
            return Gfx.Texto("Agregá ciudades para ver qué hora es en otros lugares del mundo.", x + 2, y + 4, cw, 22, 13, P.texto3)
        yy := this.AbreZona("mundo", 8, y, W - 16, H - y - 8)
        for c in this.ciudades
            this.TarjCiudad(c, A_Index, x, yy + (A_Index - 1) * 72, cw, 64)
        this.CierraZona("mundo", yy + this.ciudades.Length * 72)
    }
    static TarjCiudad(c, i, x, y, w, h) {
        P := Tema.P, id := "ci" i, t := this.HoraEn(c.zona)
        this.Vivo(id "v", x + 14, y + 6, w - 70, h - 12)
        this.Tarjeta(x, y, w, h, id), this.Hit(id, x, y, w, h, 0, , , this.MenuCi(c))
        Gfx.TextoC(Tr(c.nom), x + 18, y + 9, w - 340, 26, 15, P.texto, 0, "s", true)
        if (t = "")
            sub := Tr("No se encontró su zona horaria en Windows")
        else {
            dd := DateDiff(SubStr(t, 1, 8), SubStr(A_Now, 1, 8), "Days"), dm := Round(DateDiff(t, A_Now, "Minutes") / 15) * 15, ad := Abs(dm)
            sub := Tr(dd = 0 ? "Hoy" : dd > 0 ? "Mañana" : "Ayer") " · " (dm = 0 ? Tr("misma hora") : Trim((ad // 60 ? ad // 60 " h " : "") (Mod(ad, 60) ? Mod(ad, 60) " min " : "")) " " Tr(dm > 0 ? "más" : "menos"))
        }
        Gfx.TextoC(sub, x + 18, y + 34, w - 340, 22, 12.5, P.texto3, 0, "n", true)
        if (t != "") {
            ch := SubStr(t, 9, 2) + 0, cm := SubStr(t, 11, 2) + 0, ht := this.HoraT(ch, cm), ap := this.AmPm(ch), aw := ap = "" ? 0 : Gfx.Mide(ap, 13) + 6
            xr := x + w - 64 - aw, tw := Gfx.MideC(ht, 30, "d")
            Gfx.TextoC(ht, xr - tw - 4, y + 4, tw + 4, 56, 30, P.texto, 2, "d")
            if aw
                Gfx.Texto(ap, xr + 2, y + 27, aw, 22, 13, P.texto3)
            Gfx.Icono(ch >= 7 && ch < 19 ? "sol" : "luna", xr - tw - 40, y + 21, 22, P.texto3, 1.5)
        }
        this.BIcono(id "x", x + w - 50, y + 16, 34, 32, "borrar", () => this.BorraCiudad(c))
    }
    static MenuCi(c) => () => this.Menu("ctx", this.mx, this.my, [this.I("Quitar", "", () => this.BorraCiudad(c))])
    static Agujas(cx, cy, r, h, m, s) {                     ; un reloj de agujas
        P := Tema.P
        Gfx.Punto(cx, cy, r, P.campo), Gfx.Aro(cx, cy, r, P.borde, 1.2)
        loop 12 {
            a := A_Index * 30 * 0.0174533, l := Mod(A_Index, 3) ? 4 : 8
            Gfx.Linea(cx + (r - 5 - l) * Sin(a), cy - (r - 5 - l) * Cos(a), cx + (r - 5) * Sin(a), cy - (r - 5) * Cos(a), Mod(A_Index, 3) ? P.texto3 : P.texto2, Mod(A_Index, 3) ? 1.2 : 2)
        }
        for q in [[(Mod(h, 12) + m / 60) * 30, r * 0.5, 3.4, P.texto], [(m + s / 60) * 6, r * 0.74, 2.4, P.texto], [s * 6, r * 0.8, 1.3, P.acento]] {
            a := q[1] * 0.0174533
            Gfx.Linea(cx - 6 * Sin(a), cy + 6 * Cos(a), cx + q[2] * Sin(a), cy - q[2] * Cos(a), q[4], q[3])
        }
        Gfx.Punto(cx, cy, 3.4, P.acento)
    }
    static EligeCiudad() {
        this.pop := 0, this.vista := "edit", this.eds["cbus"].Pon(""), this.scr["elige"] := 0
        this.edi := {tipo: "ciudad", campo: "cbus"}, this.foco := "cbus", this.pickF := "", this.parpadeo := true, this.Refresca()
    }
    static SinTilde(s) {
        for q in [["á", "a"], ["é", "e"], ["í", "i"], ["ó", "o"], ["ú", "u"], ["ü", "u"], ["ñ", "n"], ["ã", "a"], ["â", "a"], ["ç", "c"]]
            s := StrReplace(s, q[1], q[2])
        return s
    }
    static filtroK := "", filtroL := ""
    static Filtra() {                                       ; se guarda: antes se recalculaba en cada cuadro al desplazar la lista
        k := Trim(this.eds["cbus"].t) "|" this.ciudades.Length "|" Tr("Agregar ciudad")
        if (k == this.filtroK)
            return this.filtroL
        t := this.SinTilde(Trim(this.eds["cbus"].t)), L := [], ya := Map()
        for c in this.ciudades
            ya[c.nom] := 1
        for q in this.lugares
            if (!ya.Has(q[1]) && (t = "" || InStr(this.SinTilde(q[1]), t) || InStr(this.SinTilde(Tr(q[1])), t)))
                L.Push(q)
        this.filtroK := k, this.filtroL := L
        return L
    }
    static AgregaCiudad(q) {
        this.ciudades.Push({nom: q[1], zona: q[2]}), this.CierraEdi(), this.GuardaDatos()
        if (this.HoraEn(q[2]) = "")
            this.Aviso("Windows no tiene la zona horaria de " Tr(q[1]))
    }
    static BorraCiudad(c) {
        for x in this.ciudades
            if (x = c) {
                this.ciudades.RemoveAt(A_Index)
                break
            }
        this.GuardaDatos(), this.Refresca()
    }

    ; ── Enfoque ────────────────────────────────────────────────────────
    static EnfDur(f) => (f = "foco" ? this.enf.foco : f = "corto" ? this.enf.corto : this.enf.largo) * 60000
    static FaseT() => this.enf.fase = "foco" ? "Foco" : this.enf.fase = "corto" ? "Descanso corto" : "Descanso largo"
    static ColFase() => this.enf.fase = "foco" ? Tema.P.acento : Tema.P.oscuro ? 0xFF5FD39A : 0xFF1F9D62
    static VEnfoque(W, H) {
        P := Tema.P, e := this.enf, ms := this.Ahora(), rest := e.corre ? e.fin - ms : e.rest, cx := 214, cy := 254, r := 112, col := this.ColFase()
        this.Vivo("e.ring", cx - r - 8, cy - r - 8, 2 * r + 16, 2 * r + 16)
        Gfx.Aro(cx, cy, r, P.texto3 & 0xFFFFFF | 0x38000000, 10), this.Arco(cx, cy, r, rest / this.EnfDur(e.fase), col, 10)
        Gfx.Texto(this.FaseT(), cx - r, cy - 64, 2 * r, 26, 15, col, 1, "s")
        Gfx.TextoC(this.DurArriba(rest), cx - r, cy - 38, 2 * r, 72, 52, P.texto, 1, "d")
        Gfx.TextoC(Tr("Bloque") " " e.n " " Tr("de") " " e.cada, cx - r, cy + 34, 2 * r, 22, 13, P.texto3, 1)
        by := cy + r + 46
        this.BRedondo("e.re", cx - 84, by, 25, "reini", () => this.EnfReini())
        this.BRedondo("e.pp", cx, by, 34, e.corre ? "pausa" : "play", () => this.EnfPlay(), true)
        this.BRedondo("e.sa", cx + 84, by, 25, "saltar", () => this.EnfSaltar())
        hy := this.hoy, t := Tr("Hoy:") " " hy.n " " Tr(hy.n = 1 ? "bloque de foco" : "bloques de foco") (hy.min ? " · " this.DurLarga(hy.min * 60000) : "")
        Gfx.TextoC(t, 20, by + 44, 2 * cx - 40, 22, 13, P.texto2, 1)
        ; a la derecha: cuánto dura cada parte
        xi := 430, wi := W - 20 - xi, yy := 100, cw := 130
        Gfx.Texto("Cuánto dura cada parte", xi + 2, yy, wi, 24, 13, P.texto2, 0, "s"), yy += 32
        F := (t, s) => (this.Tarjeta(xi, yy, wi, 60), Gfx.Texto(t, xi + 16, yy + 9, wi - cw - 40, 22, 14, P.texto, 0, "n", true), Gfx.Texto(s, xi + 16, yy + 31, wi - cw - 40, 18, 12, P.texto3, 0, "n", true), yy += 66, yy - 66)
        for q in [["foco", "Foco", "Tiempo de trabajo o estudio", this.minL], ["corto", "Descanso corto", "Entre un bloque y otro", this.desL], ["largo", "Descanso largo", "Cada tantos bloques de foco", this.largoL]] {
            y0 := F(q[2], q[3]), L := q[4], i := 0
            for v in L
                if (v = e.%q[1]%)
                    i := A_Index
            this.Combo("e." q[1], xi + wi - cw - 14, y0 + 12, cw, 36, this.MinT(L), i, this.EnfFn(q[1], L))
        }
        y0 := F("Descanso largo cada", "Cantidad de bloques de foco"), this.Combo("e.cada", xi + wi - cw - 14, y0 + 12, cw, 36, this.cadaT, this.Ind(this.cadaV, e.cada, 3), (i) => (e.cada := this.cadaV[i], e.n := Min(e.n, e.cada), this.GuardaDatos()))
        this.Tarjeta(xi, yy, wi, 60), Gfx.Texto("Seguir solo", xi + 16, yy + 9, wi - 90, 22, 14, P.texto, 0, "n", true), Gfx.Texto("Sin esperar a que toques empezar", xi + 16, yy + 31, wi - 90, 18, 12, P.texto3, 0, "n", true)
        this.Llave("e.sig", xi + wi - 58, yy + 19, this.seguir, () => (this.seguir := !this.seguir, this.GuardaCfg())), yy += 66
        this.BTexto("e.fl", xi, yy + 6, wi, 36, "Mostrar en una ventanita", () => Flota.Abre("enfoque"), false, "flota")
    }
    static minL := [10, 15, 20, 25, 30, 40, 45, 50, 60, 90], desL := [3, 5, 10, 15], largoL := [10, 15, 20, 25, 30], cadaV := [2, 3, 4, 5, 6], cadaT := ["2 bloques", "3 bloques", "4 bloques", "5 bloques", "6 bloques"]
    static MinT(L) {
        r := []
        for v in L
            r.Push(v " min")
        return r
    }
    static EnfFn(k, L) => (i) => (this.enf.%k% := L[i], !this.enf.corre && this.enf.fase = k ? this.enf.rest := this.EnfDur(k) : 0, this.GuardaDatos(), this.Refresca())
    static EnfPlay() {
        e := this.enf, ms := this.Ahora()
        if e.corre
            e.rest := Max(0, e.fin - ms), e.corre := false
        else {
            if (e.rest <= 0)
                e.rest := this.EnfDur(e.fase)
            e.fin := ms + e.rest, e.corre := true
        }
        this.GuardaDatos(), this.Refresca()
        if Flota.que
            Flota.Pinta()
    }
    static EnfReini() {
        e := this.enf, e.corre := false, e.fase := "foco", e.n := 1, e.rest := this.EnfDur("foco"), this.GuardaDatos(), this.Refresca()
        if Flota.que
            Flota.Pinta()
    }
    static EnfSaltar() => this.FinBloque(true)
    static FinBloque(salto := false) {
        e := this.enf, seguia := e.corre, era := e.fase
        if (era = "foco" && !salto)
            this.hoy.n += 1, this.hoy.min += e.foco
        if (era = "foco")
            e.fase := e.n >= e.cada ? "largo" : "corto"
        else
            e.n := era = "largo" ? 1 : e.n + 1, e.fase := "foco"
        e.rest := this.EnfDur(e.fase), e.corre := salto ? seguia : this.seguir
        if e.corre
            e.fin := this.Ahora() + e.rest
        this.GuardaDatos(), this.Refresca()
        if Flota.que
            Flota.Pinta()
        if salto
            return
        this.Sonido(this.sonidoDef)
        t := era = "foco" ? "Terminó el bloque de foco: hora de descansar" : "Terminó el descanso: a seguir"
        this.Aviso(t)
        if !this.visible {
            try TrayTip(Tr(t), "Reloj Moderno", 0x24)
        } else
            DllCall("FlashWindow", "ptr", this.hwnd, "int", 1)
    }

    ; ── Editores ───────────────────────────────────────────────────────
    static PintaEdi(W, H) {
        P := Tema.P
        Gfx.Caja(0, 0, W, H, 0, P.oscuro ? 0x78000000 : 0x40000000), this.Hit("edi.fondo", 0, 0, W, H)
        switch this.edi.tipo {
            case "alarma": this.EdiAlarma(W, H)
            case "tempo": this.EdiTempo(W, H)
            case "ciudad": this.EdiCiudad(W, H)
        }
    }
    static Picker(id, x, y, val, fn) {                      ; un número con flechas: también la rueda, las flechas del teclado y escribirlo
        P := Tema.P, f := this.pickF = id, w := 92
        this.BIcono(id "u", x + (w - 48) / 2, y, 48, 26, "arriba", () => fn.Call(1), false, 20)
        this.Fondo(id, x, y + 30, w, 64, 8, P.campo), Gfx.Borde(x, y + 30, w, 64, 8, f ? P.acento : P.borde, f ? 1.6 : 1)
        Gfx.TextoC(Format("{:02}", val), x, y + 30, w, 64, 38, P.texto, 1, "d")
        this.Hit(id, x, y + 30, w, 64, 0, (*) => (this.pickF := id, this.pickBuf := "", this.foco := ""))
        this.BIcono(id "d", x + (w - 48) / 2, y + 98, 48, 26, "abajo", () => fn.Call(-1), false, 20)
        this.picks[id] := fn
    }
    static EdiAlarma(W, H) {
        P := Tema.P, e := this.edi, an := 540, al := 486, x := (W - an) / 2, y := Max(8, (H - al) / 2)
        this.Sombra(x, y, an, al)
        Gfx.Texto(e.a ? "Cambiar la alarma" : "Nueva alarma", x + 24, y + 16, an - 48, 30, 18, P.texto, 0, "s")
        pw := 92, gx := x + (an - (2 * pw + 30 + (this.h24 ? 0 : 96))) / 2, py := y + 54
        this.Picker("pk.h", gx, py, this.h24 ? e.h : Mod(e.h + 11, 12) + 1, ObjBindMethod(this, "PonHora"))
        Gfx.TextoC(":", gx + pw, py + 30, 30, 60, 38, P.texto2, 1, "d")
        this.Picker("pk.m", gx + pw + 30, py, e.m, (d, v := "") => (e.m := v != "" ? Min(59, v) : Mod(e.m + d + 60, 60)))
        if !this.h24
            this.BTexto("e.ap", gx + 2 * pw + 46, py + 44, 80, 36, this.AmPm(e.h), () => (e.h := Mod(e.h + 12, 24)))
        yy := py + 134
        Gfx.Texto("Nombre", x + 24, yy, 200, 20, 13, P.texto2), yy += 22
        this.Campo("anom", x + 24, yy, an - 48, 36)
        if (this.eds["anom"].t = "" && this.foco != "anom")
            Gfx.Texto("Por ejemplo: Despertarse", x + 36, yy, an - 72, 36, 14, P.texto3)
        yy += 48
        Gfx.Texto("Se repite", x + 24, yy, 200, 20, 13, P.texto2), Gfx.TextoC(Tr(this.DiasT(e.dias)), x + 150, yy, an - 174, 20, 13, P.texto3, 2, "n", true), yy += 26
        loop 7 {
            on := SubStr(e.dias, A_Index, 1) = "1", dx := x + 24 + (A_Index - 1) * ((an - 48 - 42) / 6), id := "e.d" A_Index
            this.Fondo(id, dx, yy, 42, 42, 21, on ? P.acento : P.num)
            if !on
                Gfx.Borde(dx, yy, 42, 42, 21, P.borde)
            Gfx.TextoC(this.Letra(A_Index), dx, yy, 42, 42, 14, on ? P.enAcento : P.texto, 1, "s")
            this.Hit(id, dx, yy, 42, 42, this.DiaFn(A_Index))
        }
        yy += 58, hw := (an - 48 - 12) / 2
        Gfx.Texto("Sonido", x + 24, yy, hw, 20, 13, P.texto2), Gfx.Texto("Posponer", x + 36 + hw, yy, hw, 20, 13, P.texto2), yy += 22
        this.Combo("e.son", x + 24, yy, hw - 44, 36, this.ListaSon(e.son), this.IndSon(e.son), (i) => this.EligeSon(i))
        this.BIconoB("e.prob", x + 24 + hw - 38, yy, 38, 36, this.probando != "" && this.probando = e.son ? "pausa" : "play", () => this.Prueba(this.edi.son))
        this.Combo("e.pos", x + 36 + hw, yy, hw, 36, this.posL, this.Ind(this.posV, e.pospone, 3), (i) => (e.pospone := this.posV[i]))
        this.Botones(x, y + al - 54, an, [["Guardar", () => this.GuardaEdi(), true], ["Cancelar", () => this.CierraEdi()], e.a ? ["Borrar", () => this.BorraAlarma(e.a)] : 0])
    }
    static DiaFn(i) => () => (e := this.edi, e.dias := SubStr(e.dias, 1, i - 1) (SubStr(e.dias, i, 1) = "1" ? "0" : "1") SubStr(e.dias, i + 1))
    static EdiTempo(W, H) {
        P := Tema.P, e := this.edi, an := 520, al := 372, x := (W - an) / 2, y := Max(8, (H - al) / 2)
        this.Sombra(x, y, an, al)
        Gfx.Texto(e.x ? "Cambiar el temporizador" : "Nuevo temporizador", x + 24, y + 16, an - 48, 30, 18, P.texto, 0, "s")
        pw := 92, gx := x + (an - (3 * pw + 60)) / 2, py := y + 54
        for q in [["pk.h", "h", 99, "horas"], ["pk.m", "m", 59, "minutos"], ["pk.s", "s", 59, "segundos"]] {
            px := gx + (A_Index - 1) * (pw + 30)
            this.Picker(q[1], px, py, e.%q[2]%, this.PickFn(q[2], q[3]))
            Gfx.Texto(q[4], px, py + 126, pw, 18, 12, P.texto3, 1)
            if (A_Index < 3)
                Gfx.TextoC(":", px + pw, py + 30, 30, 60, 38, P.texto2, 1, "d")
        }
        yy := py + 156
        Gfx.Texto("Nombre", x + 24, yy, 200, 20, 13, P.texto2), yy += 22
        this.Campo("tnom", x + 24, yy, an - 48, 36)
        if (this.eds["tnom"].t = "" && this.foco != "tnom")
            Gfx.Texto("Por ejemplo: Fideos", x + 36, yy, an - 72, 36, 14, P.texto3)
        this.Botones(x, y + al - 54, an, [["Guardar", () => this.GuardaEdi(), true], ["Cancelar", () => this.CierraEdi()], e.x ? ["Borrar", () => this.BorraTempo(e.x)] : 0])
    }
    static PickFn(k, mx) => (d, v := "") => (this.edi.%k% := v != "" ? Min(mx, v) : Mod(this.edi.%k% + d + mx + 1, mx + 1))
    static EdiCiudad(W, H) {
        P := Tema.P, an := 520, al := Min(H - 16, 480), x := (W - an) / 2, y := Max(8, (H - al) / 2), L := this.Filtra()
        this.Sombra(x, y, an, al)
        Gfx.Texto("Agregar ciudad", x + 24, y + 16, an - 48, 30, 18, P.texto, 0, "s")
        this.Campo("cbus", x + 24, y + 56, an - 48, 38)
        if (this.eds["cbus"].t = "")
            Gfx.Icono("lupa", x + 36, y + 66, 17, P.texto3, 1.4), Gfx.Texto("Buscar una ciudad", x + 60, y + 56, an - 100, 38, 14, P.texto3)
        yy := this.AbreZona("elige", x + 8, y + 104, an - 16, al - 104 - 66)
        for q in L {
            ry := yy + (A_Index - 1) * 40, id := "el" A_Index
            if (ry > y + al || ry + 40 < y + 104)
                continue
            this.Fondo(id, x + 14, ry, an - 28, 38, 6)
            Gfx.TextoC(Tr(q[1]), x + 28, ry, an - 200, 38, 14, P.texto, 0, "n", true)
            if ((t := this.HoraEn(q[2])) != "")
                Gfx.TextoC(this.HoraT(SubStr(t, 9, 2) + 0, SubStr(t, 11, 2) + 0) (this.h24 ? "" : " " Tr(this.AmPm(SubStr(t, 9, 2) + 0))), x + an - 180, ry, 150, 38, 13.5, P.texto3, 2)
            this.Hit(id, x + 14, ry, an - 28, 38, this.AgregaFn(q))
        }
        if !L.Length
            Gfx.Texto("No hay ninguna ciudad con ese nombre en la lista", x + 28, yy + 8, an - 56, 22, 13, P.texto3)
        this.CierraZona("elige", yy + L.Length * 40)
        this.Botones(x, y + al - 54, an, [["Cancelar", () => this.CierraEdi()]])
    }
    static AgregaFn(q) => () => this.AgregaCiudad(q)
    static GuardaEdi() {
        switch this.edi.tipo {
            case "alarma": this.GuardaAlarma()
            case "tempo": this.GuardaTempo()
            case "ciudad":
                if (L := this.Filtra()).Length
                    this.AgregaCiudad(L[1])
        }
    }
    static CierraEdi() {
        if (this.probando != "")
            this.probando := "", this.Sonido("")
        this.edi := 0, this.foco := "", this.pickF := "", this.pickBuf := "", this.Refresca()
    }

    ; ── Cuando suena ───────────────────────────────────────────────────
    static PintaSuena(W, H) {
        P := Tema.P, s := this.sonando, al := s.tipo = "alarma"
        Gfx.Caja(0, 0, W, H, 0, Tema.opaco ? P.fondo | 0xFF000000 : P.oscuro ? 0xF0141416 : 0xF0F6F6F8), this.Hit("s.fondo", 0, 0, W, H)
        cy := H / 2 - 40, lat := Mod(A_TickCount // 350, 2)
        this.Vivo("s.ic", W / 2 - 70, cy - 170, 140, 140)
        Gfx.Punto(W / 2, cy - 100, 54 + lat * 8, P.acento & 0xFFFFFF | 0x26000000), Gfx.Punto(W / 2, cy - 100, 44, P.acento & 0xFFFFFF | 0x30000000)
        Gfx.Icono(al ? "alarma" : "arena", W / 2 - 28 + (al ? (lat ? 2 : -2) : 0), cy - 128, 56, P.acento, 2.2)
        t := al ? this.HoraT(s.r.h, s.r.m) (this.h24 ? "" : " " Tr(this.AmPm(s.r.h))) : "00:00"
        Gfx.TextoC(t, 20, cy - 36, W - 40, 80, 58, P.texto, 1, "d")
        Gfx.TextoC(al ? (s.r.nom = "" ? Tr("Alarma") : s.r.nom) : this.NomTempo(s.r), 20, cy + 44, W - 40, 32, 20, P.texto, 1, "s", true)
        Gfx.Texto(al ? (s.tarde ? "Sonó tarde porque la PC estaba suspendida" : "") : "Terminó el temporizador", 20, cy + 78, W - 40, 24, 14, P.texto2, 1)
        bw := 210, by := cy + 124
        this.BTexto("s.pos", W / 2 - bw - 6, by, bw, 44, al ? (s.r.pospone ? "Posponer " s.r.pospone " min" : "Posponer 10 min") : "Un minuto más", () => this.Calla(al ? "posponer" : "mas1"))
        this.BTexto("s.ok", W / 2 + 6, by, bw, 44, "Detener", () => this.Calla(), true)
        Gfx.Texto("Enter: detener · Espacio: " (al ? "posponer" : "un minuto más"), 20, by + 58, W - 40, 20, 12, P.texto3, 1)
    }

    ; ── La ventanita ───────────────────────────────────────────────────
    static FlotaInfo() {                                    ; lo que muestra la ventanita, o 0 si ya no existe
        q := Flota.que, ms := this.Ahora()
        if (q = "crono")
            return {ic: "crono", tit: Tr("Cronómetro"), t: this.Dur(this.CroTotal(), true), corre: this.cro.corre, frac: -1, col: Tema.P.acento}
        if (q = "enfoque") {
            e := this.enf, r := e.corre ? e.fin - ms : e.rest
            return {ic: "foco", tit: Tr(this.FaseT()) " · " e.n "/" e.cada, t: this.DurArriba(r), corre: e.corre, frac: r / this.EnfDur(e.fase), col: this.ColFase()}
        }
        if (SubStr(q, 1, 1) = "t")
            for x in this.temps
                if ("t" x.id = q) {
                    r := x.corre ? x.fin - ms : x.rest
                    return {ic: "arena", tit: this.NomTempo(x), t: this.DurArriba(r), corre: x.corre, frac: r / x.dur, col: Tema.P.acento}
                }
        return 0
    }
    static FlotaPlay() {
        q := Flota.que
        if (q = "crono")
            return this.CroPlay()
        if (q = "enfoque")
            return this.EnfPlay()
        for x in this.temps
            if ("t" x.id = q)
                return this.TempoPlay(x)
    }
    static FlotaMas() {
        for x in this.temps
            if ("t" x.id = Flota.que)
                return this.TempoMas(x, 60000)
    }
    static FlotaAbre() {                                    ; doble clic: la ventana grande en esa sección
        q := Flota.que, this.sec := q = "crono" ? "crono" : q = "enfoque" ? "enfoque" : "tempo", this.vista := "edit", this.Muestra()
    }

    ; ── Pantalla completa ──────────────────────────────────────────────
    static anchoTam := 0, anchoNum := 0, anchoDos := 0
    static minG := ""
    static PonGrande(on) {
        if (on = this.grande)
            return
        this.pop := 0, this.edi := 0, this.foco := "", this.vista := "edit", this.captura := ""
        if on {
            this.GuardaPos(), r := Buffer(16, 0), DllCall("GetWindowRect", "ptr", this.hwnd, "ptr", r)
            this.rectG := [NumGet(r, 0, "int"), NumGet(r, 4, "int"), NumGet(r, 8, "int") - NumGet(r, 0, "int"), NumGet(r, 12, "int") - NumGet(r, 4, "int")]
            m := DllCall("MonitorFromWindow", "ptr", this.hwnd, "uint", 2, "ptr"), mi := Buffer(40, 0), NumPut("uint", 40, mi), DllCall("GetMonitorInfoW", "ptr", m, "ptr", mi)
            x := NumGet(mi, 4, "int"), y := NumGet(mi, 8, "int"), this.grande := true
            Tema.Dwm(this.hwnd, 33, 1)                      ; sin esquinas redondeadas
            DllCall("SetWindowPos", "ptr", this.hwnd, "ptr", -1, "int", x, "int", y, "int", NumGet(mi, 12, "int") - x, "int", NumGet(mi, 16, "int") - y, "uint", 0x40)
        } else {
            this.grande := false, q := this.rectG
            DllCall("SetWindowPos", "ptr", this.hwnd, "ptr", this.fijada ? -1 : -2, "int", q[1], "int", q[2], "int", q[3], "int", q[4], "uint", 0x40)
            Tema.Aplica(this.hwnd)
        }
        this.Despierto(), this.CroTimer(), this.Refresca()
    }
    static CambiaTenue() => (this.tenue := !this.tenue, this.Refresca())
    static VGrande(W, H) {
        hh := A_Hour + 0, mm := A_Min + 0, this.minG := A_Min, c := this.tenue ? 0xFF8A3B32 : 0xFFEDEDED, c2 := this.tenue ? 0xFF7A3530 : 0xFFC4C4C4, c3 := this.tenue ? 0xFF6A2E28 : 0xFF8E8E8E
        Gfx.Limpia(0xFF000000)
        this.Hit("g.fondo", 0, 0, W, H, 0, (x, y, d) => d ? this.PonGrande(false) : 0)
        dx := 0, dy := 0                                    ; quieto: que no se mueva nada al cambiar el minuto
        t := this.HoraT(hh, mm), ap := this.AmPm(hh), tam := Min(W / 3.4, H / 2.3), aw := ap = "" ? 0 : Gfx.Mide(ap, tam * 0.2) + tam * 0.08
        ; cada número ocupa el mismo ancho: si no, al aparecer un 1 (más angosto) se corría toda la hora
        if (this.anchoTam != tam) {
            this.anchoTam := tam, this.anchoNum := 0, this.anchoDos := Gfx.MideC(":", tam, "d")
            loop 10
                this.anchoNum := Max(this.anchoNum, Gfx.MideC(String(A_Index - 1), tam, "d"))
        }
        tw := 0
        for ch in StrSplit(t)
            tw += IsDigit(ch) ? this.anchoNum : ch = ":" ? this.anchoDos : Gfx.MideC(ch, tam, "d")
        x0 := (W - tw - aw) / 2 + dx, y0 := H / 2 - tam * 0.78 + dy, xc := x0
        for ch in StrSplit(t) {
            cw := IsDigit(ch) ? this.anchoNum : ch = ":" ? this.anchoDos : Gfx.MideC(ch, tam, "d")
            Gfx.TextoC(ch, xc - 20, y0, cw + 40, tam * 1.3, tam, c, 1, "d"), xc += cw
        }
        if aw
            Gfx.Texto(ap, x0 + tw + tam * 0.08, y0 + tam * 0.78, aw + 40, tam * 0.4, tam * 0.2, c2)
        Gfx.TextoC(this.FechaT(A_Now), dx, y0 + tam * 1.3, W, tam * 0.26, tam * 0.13, c2, 1)
        if (pr := this.LaProxima())
            Gfx.Icono("alarma", W / 2 - Gfx.MideC(this.CuandoT(pr.t), tam * 0.1) / 2 - tam * 0.16 + dx, y0 + tam * 1.62, tam * 0.11, c2, 1.6)
                , Gfx.TextoC(this.CuandoT(pr.t), dx, y0 + tam * 1.56, W, tam * 0.24, tam * 0.1, c2, 1)
        for q in [["g.ten", "tenue", () => this.CambiaTenue()], ["g.sal", "cerrar", () => this.PonGrande(false)]] {
            bx := W - 112 + (A_Index - 1) * 52
            this.Fondo(q[1], bx, 16, 44, 40, 8), Gfx.Icono(q[2], bx + 12, 24, 20, c3, 1.6), this.Hit(q[1], bx, 16, 44, 40, q[3])
        }
        Gfx.Texto("Esc para salir · T para atenuar", 0, H - 46, W, 28, 15, c3, 1)
    }

    ; ── Atajos de teclado ──────────────────────────────────────────────
    static PonAtajos(on := true) {
        static puestos := []
        for k in puestos
            try Hotkey(k, "Off")
        puestos := []
        if !on
            return
        for q in [[this.atajoAbre, ObjBindMethod(this, "HaceAbre")], [this.atajoPlay, ObjBindMethod(this, "HacePlay")]]
            if (q[1] != "")
                try {
                    Hotkey(q[1], q[2], "On"), puestos.Push(q[1])
                } catch
                    this.Aviso("Windows no dejó usar el atajo " this.AtajoT(q[1]))
    }
    static AtajoT(h) {                                      ; «^!vk54» → «Ctrl+Alt+T»
        if (h = "")
            return ""
        t := (InStr(h, "^") ? "Ctrl+" : "") (InStr(h, "!") ? "Alt+" : "") (InStr(h, "+") ? (Lengua.lang = "en" ? "Shift+" : "Mayús+") : "") (InStr(h, "#") ? "Win+" : "")
        k := GetKeyName(RegExReplace(h, "^[\^!+#]+"))
        return t (StrLen(k) = 1 ? StrUpper(k) : k)
    }
    static BotonAtajo(k, x, y, w) {
        P := Tema.P, v := this.%"atajo" k%, cap := this.captura = k, bw := v != "" && !cap ? w - 44 : w
        t := cap ? Tr("Apretá las teclas…") : v = "" ? Tr("Elegir atajo") : this.AtajoT(v)
        this.Fondo("at" k, x, y, bw, 36, 6, cap ? P.sel : P.num), Gfx.Borde(x, y, bw, 36, 6, cap ? P.acento : P.borde, cap ? 1.6 : 1)
        Gfx.TextoC(t, x, y - 1, bw, 36, 13.5, v = "" && !cap ? P.texto2 : P.texto, 1, cap ? "n" : "s", true)
        this.Hit("at" k, x, y, bw, 36, () => (this.captura := k, this.PonAtajos(false), this.Refresca()))
        if (bw < w)
            this.BIconoB("ax" k, x + w - 38, y, 38, 36, "cerrar", () => (this.%"atajo" k% := "", this.PonAtajos(), this.GuardaCfg(), this.Refresca()))
    }
    static TomaAtajo(vk, c, a, s) {                           ; eligiendo un atajo: la próxima combinación que se apriete
        k := this.captura
        if (vk = 0x1B)
            return (this.captura := "", this.PonAtajos(), this.Refresca(), true)
        if (vk = 0x08 || vk = 0x2E)
            return (this.%"atajo" k% := "", this.captura := "", this.PonAtajos(), this.GuardaCfg(), this.Refresca(), true)
        for m in [0x10, 0x11, 0x12, 0x5B, 0x5C, 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5]
            if (vk = m)                                     ; todavía falta la tecla de verdad
                return true
        w := GetKeyState("LWin") || GetKeyState("RWin"), f := vk >= 0x70 && vk <= 0x87
        if !(c || a || w || f)
            return (this.Aviso("Usá Ctrl, Alt o Windows junto con otra tecla"), true)
        h := (c ? "^" : "") (a ? "!" : "") (s ? "+" : "") (w ? "#" : "") Format("vk{:02X}", vk)
        if (h = (k = "Abre" ? this.atajoPlay : this.atajoAbre))
            return (this.Aviso("Ese atajo ya lo usa la otra acción"), true)
        this.%"atajo" k% := h, this.captura := "", this.PonAtajos(), this.GuardaCfg(), this.Aviso("Listo: " this.AtajoT(h)), this.Refresca()
        return true
    }
    static HaceAbre(*) {
        if !(this.visible && WinActive("ahk_id " this.hwnd))
            return this.Muestra()
        if this.bandeja
            this.Oculta()
        else
            this.Estado(6)
    }
    static HacePlay(*) {
        if Flota.que
            this.FlotaPlay(), i := this.FlotaInfo(), t := i ? i.tit : ""
        else
            this.CroPlay(), i := {corre: this.cro.corre}, t := Tr("Cronómetro")
        if (i && !(this.visible && WinActive("ahk_id " this.hwnd)) && !Flota.que && this.bandeja)
            try TrayTip(t ": " Tr(i.corre ? "en marcha" : "en pausa"), "Reloj Moderno", 0x24)
    }

    ; ── Ajustes ────────────────────────────────────────────────────────
    static modos := ["Sistema", "Oscuro", "Claro"], intensidades := ["Más transparente", "Normal", "Más opaco"], origenes := ["Automático", "Windows", "Fondo de pantalla"], zooms := [90, 100, 110, 125]
    static sonarV := [1, 3, 5, 10, 15, 30], sonarL := ["1 minuto", "3 minutos", "5 minutos", "10 minutos", "15 minutos", "30 minutos"]
    static VAjus(x, y, w, h) {
        P := Tema.P, an := Min(760, w - 40), xi := x + (w - an) / 2, wi := an, cw := Min(220, wi * 0.4)
        yy := this.AbreZona("ajus", x, y, w - 2, h - 2)
        yy := this.Titulo("Ajustes", "Se aplican al instante y quedan guardados.  ·  Versión " this.version, xi, yy) - 4
        F := (t, s, al := 62) => (Gfx.Caja(xi, yy, wi, al, 7, P.fun), Gfx.Borde(xi, yy, wi, al, 7, P.borde), Gfx.Texto(t, xi + 16, yy + 10, wi - cw - 50, 22, 14, P.texto, 0, "n", true), Gfx.Texto(s, xi + 16, yy + 32, wi - cw - 46, 18, 12, P.texto3, 0, "n", true), yy += al + 5, yy - al - 5)
        S := (t) => (Gfx.Texto(t, xi + 2, yy + 6, 300, 24, 13, P.texto2, 0, "s"), yy += 34)
        cx := xi + wi - cw - 14, K := (id, q, L, i, fn) => this.Combo(id, cx, q + 13, cw, 36, L, i, fn)
        V := (id, q, k, fn := 0) => this.Llave(id, xi + wi - 58, q + 20, this.%k%, () => (this.%k% := !this.%k%, fn ? fn.Call() : 0, this.GuardaCfg()))
        AC := () => (S("Actualizaciones"), q := F(Actualiza.Titulo, Actualiza.Detalle), Actualiza.Boton(cx, q + 13, cw), q := F("Buscar actualizaciones automáticamente", Actualiza.DetCada), this.Combo("asac", cx, q + 13, cw, 36, Actualiza.cadaT, Actualiza.Cual, (i) => Actualiza.PonCada(i)))
        AC()
        S("Idioma"), K("aidm", F("Idioma de los menús y botones", "Language · Idioma"), Lengua.nombres, Lengua.lang = "en" ? 2 : 1, ObjBindMethod(this, "PonIdioma"))
        S("Reloj")
        V("ah24", F("Formato de 24 horas", this.h24 ? "Por ejemplo, 18:30" : "Por ejemplo, 6:30 p. m."), "h24", () => this.Refresca())
        q := F("Sonido", "Para las alarmas nuevas, los temporizadores y el enfoque")
        this.Combo("ason", cx, q + 13, cw - 44, 36, this.ListaSon(this.sonidoDef), this.IndSon(this.sonidoDef), (i) => this.EligeSon(i, "def"))
        this.BIconoB("aprob", cx + cw - 38, q + 13, 38, 36, this.probando != "" && this.probando = this.sonidoDef ? "pausa" : "play", () => this.Prueba(this.sonidoDef))
        K("asonar", F("Cuánto tiempo suena", "Si nadie la apaga, después de eso se calla sola"), this.sonarL, this.Ind(this.sonarV, this.sonar, 3), (i) => (this.sonar := this.sonarV[i], this.GuardaCfg()))
        S("Funcionamiento")
        V("aban", F("Ícono junto a la hora", this.bandeja ? "Al cerrar la ventana, el Reloj sigue funcionando ahí" : "Al cerrar la ventana, el Reloj se cierra y no suena nada"), "bandeja", () => this.PonBandeja())
        V("aini", F("Iniciar con Windows", "Para que todo suene desde que prendés la PC, sin abrir el Reloj"), "inicio", () => this.PonInicio())
        V("adesp", F("Despertar la PC para que suene", this.despMal != "" ? "Windows no dejó programarlo: " this.despMal : "Si está suspendida, Windows la despierta un minuto antes"), "despertar", () => (this.despT := "~", this.despSucio := true))
        S("Atajos de teclado")
        Gfx.Texto("Funcionan desde cualquier programa, aunque el Reloj esté escondido.", xi + 2, yy - 6, wi, 20, 12, P.texto3, 0, "n", true), yy += 18
        q := F("Abrir o esconder el Reloj", "Tocá el botón y apretá las teclas que quieras"), this.BotonAtajo("Abre", cx, q + 13, cw)
        q := F("Empezar o pausar", "Lo de la ventanita o, si no hay ninguna, el cronómetro"), this.BotonAtajo("Play", cx, q + 13, cw)
        S("Pantalla completa")
        q := F("Reloj en pantalla completa", "Para dejar la PC como reloj de mesa de luz. Esc para salir"), this.BTexto("agran", cx, q + 13, cw, 36, "Mostrar (F11)", () => this.PonGrande(true))
        V("apant", F("Que la pantalla no se apague", "Mientras el reloj está en pantalla completa"), "pantallaOn", () => this.Despierto())
        S("Apariencia")
        K("amat", F("Material de la ventana", Tema.material = "Sólido" ? "Tono liso, sin transparencia" : Tema.plano ? (Tema.material = "Acrílico" && Tema.motor = "Automático" && !Tema.SinTransp() ? "Gris acrílico liso, igual que en rustyfiles" : "Tono liso: tu Windows no está mostrando la transparencia") : Tema.falso ? (Papel.Vivo() ? "Vidrio en vivo: se ve lo que hay detrás de la ventana" : "Dibujado por el programa con tu fondo de pantalla") : "Dibujado por Windows"), Tema.materiales, this.Ind(Tema.materiales, Tema.material), ObjBindMethod(this, "PonTema", "material", Tema.materiales))
        K("aton", F("Color de fondo", Tema.opaco && Tema.P.oscuro ? "El de cada material, o el gris azulado del tema graphite de rustyfiles" : "Se nota en el tema oscuro y con el fondo liso"), Tema.tonos, this.Ind(Tema.tonos, Tema.tono), ObjBindMethod(this, "PonTema", "tono", Tema.tonos))
        K("amot", F("Origen del efecto", Tema.motor = "Fondo de pantalla" ? "Todos los materiales, menos Sólido, muestran tu fondo desenfocado" : "Automático elige lo mejor para cada material"), this.origenes, this.Ind(this.origenes, Tema.motor), ObjBindMethod(this, "PonMotor"))
        K("aint", F("Transparencia", Tema.opaco ? "Con este material no cambia nada: el fondo es liso" : "Cuánto se ve lo que hay detrás"), this.intensidades, this.Ind(this.intensidades, Tema.intens), ObjBindMethod(this, "PonTema", "intens", this.intensidades))
        if (Tema.material = "HyperGlass" && !Tema.plano) {   ; HyperGlass: los mismos ajustes que rustyfiles
            K("avmo", F("Motor del vidrio", Tema.vidrioWin ? Tema.porque : "Propio: todos los ajustes, quieto al arrastrar"), ["Windows", "Propio"], Tema.vidrioWin ? 1 : 2, (i) => this.PonVidrio("vidrioWin", i = 1))
            if Tema.UsaWindows() {                           ; el desenfoque lo pone Windows: solo se elige el tinte y la capa
                q := F("Configuración de HyperGlass", "Los cambios se ven al instante"), this.BTexto("avre", xi + wi - 214, q + 13, 200, 36, "Restablecer valores", () => this.PonVidrio("todo"))
                for r in [["tinte", "Tinte", "Cuánto tono del tema va encima del vidrio"], ["capa", "Capa de superficie", "Cuánto cubren el vidrio los fondos. Muy baja, cuesta leer"]] {
                    q := F(r[2], r[3]), cl := r[1]                ; ojo: no usar «k», que es la misma variable que K
                    this.Desliza("av" cl, xi + wi - 214, q + 31, 160, Tema.%cl% / 100, this.VidrioFn(cl))
                    Gfx.TextoC(Tema.%cl%, xi + wi - 50, q + 20, 36, 22, 13, P.texto2, 2)
                }
            } else {
                q := F("Ver lo que hay detrás", !Papel.vivoOk ? "Tu Windows no lo permite: se ve el fondo de pantalla" : Tema.vivo ? "En vivo: íconos y ventanas de atrás" : "Solo el fondo de pantalla. La ventana sale en las capturas")
                this.Llave("avvi", xi + wi - 58, q + 20, Tema.vivo && Papel.vivoOk, () => this.PonVidrio("vivo"))
                if Papel.Vivo() {
                    q := F("Configuración de HyperGlass", "Los cambios se ven al instante"), this.BTexto("avre", xi + wi - 214, q + 13, 200, 36, "Restablecer valores", () => this.PonVidrio("todo"))
                    for r in [["escarcha", "Escarcha", "Cuánto se desenfoca. En 0 es transparente"]
                        , ["tinte", "Tinte", "Cuánto tono del tema va encima del vidrio"]
                        , ["refraccion", "Refracción de bordes", "Cuánto desvían los bordes lo de atrás"], ["saturacion", "Saturación de color", "Qué tan intensos se ven los colores"]
                        , ["capa", "Capa de superficie", "Cuánto cubren el vidrio los fondos. Muy baja, cuesta leer"]] {
                        q := F(r[2], r[3]), cl := r[1]                ; ojo: no usar «k», que es la misma variable que K
                        this.Desliza("av" cl, xi + wi - 214, q + 31, 160, Tema.%cl% / 100, this.VidrioFn(cl))
                        Gfx.TextoC(Tema.%cl%, xi + wi - 50, q + 20, 36, 22, 13, P.texto2, 2)
                    }
                    q := F("Sin refracción si está maximizada", "Desactiva la refracción de bordes en las ventanas maximizadas"), this.Llave("avrm", xi + wi - 58, q + 20, Tema.refMax, () => this.PonVidrio("refMax"))
                    q := F("Congelar el vidrio cuando no esté al frente", "Guarda la última imagen y gasta menos"), this.Llave("avco", xi + wi - 58, q + 20, Tema.congela, () => this.PonVidrio("congela"))
                }
            }
        }
        K("amod", F("Tema", "Oscuro, claro o el que use Windows"), this.modos, this.Ind(this.modos, Tema.modo), ObjBindMethod(this, "PonTema", "modo", this.modos))
        q := F("Color de acento", Tema.acento = "Sistema" ? "Sistema (el de Windows)" : Tema.acento), px := xi + wi - 14 - Tema.ordenCol.Length * 28
        for n in Tema.ordenCol {
            c := n = "Sistema" ? 0 : 0xFF000000 | Tema.colores[n][P.oscuro ? 1 : 2], id := "ac" n, mx := px + 14
            if c
                Gfx.Punto(mx, q + 31, 9, c)
            else
                Gfx.Aro(mx, q + 31, 8.5, P.texto2, 1.4), Gfx.Texto("A", mx - 9, q + 21, 18, 19, 11, P.texto2, 1, "s")
            if (Tema.acento = n)
                Gfx.Aro(mx, q + 31, 12, P.texto, 1.6)
            else if (this.sobre == id)
                Gfx.Aro(mx, q + 31, 12, P.texto3, 1.2)
            this.Hit(id, px, q + 17, 28, 28, ObjBindMethod(this, "PonAc", n)), px += 28
        }
        K("azoo", F("Tamaño de la interfaz", "Agranda o achica menús y botones"), ["90 %", "100 %", "110 %", "125 %"], this.Ind(this.zooms, this.escala, 2), ObjBindMethod(this, "PonZoom"))
        K("alet", F("Letra de los menús", "Nítido usa el ClearType de Windows cuando el fondo es liso"), ["Nítido", "Suave"], Gfx.letra = "Suave" ? 2 : 1, ObjBindMethod(this, "PonLetra"))
        q := F("Animaciones", "Al minimizar, maximizar y pasar el mouse"), this.Llave("aani", xi + wi - 58, q + 20, this.animV, () => this.AlternaAnim())
        S("Más")
        q := F("Cerrar Reloj Moderno", "Nada va a sonar hasta que lo abras otra vez"), this.BTexto("asal", cx, q + 13, cw, 36, "Cerrar", () => SetTimer(() => ExitApp(), -1))
        Gfx.Texto("Hecho por EsqueletonBX con AutoHotkey 2.0.35. No necesitás instalar AutoHotkey para usarlo.", xi + 2, yy + 8, wi, 22, 12, P.texto3), yy += 44
        this.CierraZona("ajus", yy)
    }
}

; ══════════════════════════ VENTANITA FLOTANTE ════════════════════════
; Una ventana chica, siempre encima de todo, con un temporizador, el cronómetro o el enfoque.
; Se dibuja con transparencia propia (UpdateLayeredWindow) usando las mismas piezas de Gfx.
class Flota {
    static que := "", hwnd := 0, x := "", y := "", w := 260, h := 92, hits := [], nueva := true
    static Abre(que) {
        this.que := que
        if !this.hwnd {
            this.gui := Gui("-Caption +ToolWindow +AlwaysOnTop -DPIScale +E0x80000", "Reloj Moderno"), this.hwnd := this.gui.Hwnd
            OnMessage(0x201, ObjBindMethod(this, "MBaja")), OnMessage(0x203, ObjBindMethod(this, "MBaja")), OnMessage(0x232, ObjBindMethod(this, "MFin")), OnMessage(0x216, ObjBindMethod(this, "MMueve"))
        }
        if !App.FlotaInfo()
            return this.Cierra()
        this.nueva := true, this.Pinta(), DllCall("ShowWindow", "ptr", this.hwnd, "int", 4)
        App.CroTimer(), App.GuardaCfg()
    }
    static Cierra() {
        if this.hwnd
            DllCall("ShowWindow", "ptr", this.hwnd, "int", 0)
        this.que := "", App.CroTimer(), App.GuardaCfg()
    }
    static Pinta() {
        if (this.que = "" || !this.hwnd)
            return
        if !(i := App.FlotaInfo())
            return this.Cierra()
        Critical
        k := App.dpi / 96, pw := Round(this.w * k), ph := Round(this.h * k)
        dc := Gfx.Seccion(pw, ph, &hb, &bits)
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", pw, "int", ph, "int", pw * 4, "int", 0xE200B, "ptr", bits, "ptr*", &bmp := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", bmp, "ptr*", &g := 0)
        DllCall("gdiplus\GdipSetSmoothingMode", "ptr", g, "int", 4), DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)
        DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", g, "int", 4), DllCall("gdiplus\GdipScaleWorldTransform", "ptr", g, "float", k, "float", k, "int", 0)
        og := Gfx.g, Gfx.g := g, Gfx.Zona()
        try this.Dibuja(i)
        Gfx.g := og
        DllCall("gdiplus\GdipDeleteGraphics", "ptr", g), DllCall("gdiplus\GdipDisposeImage", "ptr", bmp)
        if (this.nueva || this.x = "") {                    ; la primera vez: donde quedó, o abajo a la derecha
            MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
            ok := false
            if (this.x != "" && this.y != "")
                loop MonitorGetCount() {
                    MonitorGetWorkArea(A_Index, &l2, &t2, &r2, &b2)
                    ok := ok || this.x >= l2 - 20 && this.x < r2 - 60 && this.y >= t2 - 10 && this.y < b2 - 30
                }
            if !ok
                this.x := r - pw - Round(16 * k), this.y := b - ph - Round(16 * k)
            mo := DllCall("MonitorFromPoint", "int64", (this.y << 32) | (this.x & 0xFFFFFFFF), "uint", 2, "ptr"), mi := Buffer(40, 0), NumPut("uint", 40, mi), DllCall("GetMonitorInfoW", "ptr", mo, "ptr", mi)
            this.x := Max(NumGet(mi, 20, "int"), Min(this.x, NumGet(mi, 28, "int") - pw)), this.y := Max(NumGet(mi, 24, "int"), Min(this.y, NumGet(mi, 32, "int") - ph))
            pt := Buffer(8), NumPut("int", this.x, "int", this.y, pt), this.nueva := false
        } else
            pt := 0
        sz := Buffer(8), NumPut("int", pw, "int", ph, sz), src := Buffer(8, 0), bl := Buffer(4), NumPut("uchar", 0, "uchar", 0, "uchar", 255, "uchar", 1, bl)
        DllCall("UpdateLayeredWindow", "ptr", this.hwnd, "ptr", 0, "ptr", pt, "ptr", sz, "ptr", dc, "ptr", src, "uint", 0, "ptr", bl, "uint", 2)
        DllCall("DeleteDC", "ptr", dc), DllCall("DeleteObject", "ptr", hb)
    }
    static Dibuja(i) {
        P := Tema.P, w := this.w, h := this.h
        Gfx.Limpia(0)
        Gfx.Caja(1, 1, w - 2, h - 2, 12, P.tarjeta & 0xFFFFFF | 0xF6000000), Gfx.Borde(1, 1, w - 2, h - 2, 12, P.oscuro ? 0x40FFFFFF : 0x30000000)
        Gfx.Icono(i.ic, 14, 11, 15, i.col, 1.5), Gfx.TextoC(i.tit, 36, 6, w - 96, 24, 12, P.texto2, 0, "n", true)
        Gfx.TextoC(i.t, 12, 26, w - (SubStr(this.que, 1, 1) = "t" ? 126 : 84), 54, StrLen(i.t) > 7 ? 26 : 32, P.texto, 0, "d")
        if (i.frac >= 0)
            Gfx.Caja(14, h - 12, w - 92, 3, 1.5, P.texto3 & 0xFFFFFF | 0x40000000), Gfx.Caja(14, h - 12, Max(3, (w - 92) * Min(1, i.frac)), 3, 1.5, i.col)
        cx := w - 42, cy := 52
        Gfx.Punto(cx, cy, 22, P.acento), Gfx.Icono(i.corre ? "pausa" : "play", cx - 9 + (i.corre ? 0 : 1), cy - 9, 18, P.enAcento, 2)
        Gfx.Icono("cerrar", w - 26, 9, 12, P.texto3, 1.4)
        this.hits := [["pp", w - 66, 28, 48, 48], ["x", w - 34, 2, 32, 26]]
        if (SubStr(this.que, 1, 1) = "t")                   ; temporizador: un minuto más sin abrir la ventana
            Gfx.Caja(w - 112, 40, 40, 24, 12, P.num), Gfx.Borde(w - 112, 40, 40, 24, 12, P.borde), Gfx.TextoC("+1", w - 112, 39, 40, 24, 12, P.texto2, 1), this.hits.Push(["m1", w - 114, 36, 44, 32])
    }
    static MBaja(w, l, m, h) {
        if (h != this.hwnd)
            return
        k := App.dpi / 96, x := (l << 48 >> 48) / k, y := (l << 32 >> 48) / k
        for q in this.hits
            if (x >= q[2] && x < q[2] + q[4] && y >= q[3] && y < q[3] + q[5]) {
                q[1] = "pp" ? App.FlotaPlay() : q[1] = "m1" ? App.FlotaMas() : this.Cierra()
                return 0
            }
        if (m = 0x203)
            return (App.FlotaAbre(), 0)
        PostMessage(0xA1, 2, 0, , "ahk_id " h)              ; se arrastra desde cualquier otro lado
        return 0
    }
    ; mientras se arrastra: no se va de la pantalla ni queda debajo de la barra de tareas, y se pega a los bordes
    static MMueve(w, l, m, h) {
        if (h != this.hwnd)
            return
        x := NumGet(l, 0, "int"), y := NumGet(l, 4, "int"), an := NumGet(l, 8, "int") - x, al := NumGet(l, 12, "int") - y
        mo := DllCall("MonitorFromRect", "ptr", l, "uint", 2, "ptr"), mi := Buffer(40, 0), NumPut("uint", 40, mi), DllCall("GetMonitorInfoW", "ptr", mo, "ptr", mi)
        a1 := NumGet(mi, 20, "int"), b1 := NumGet(mi, 24, "int"), a2 := NumGet(mi, 28, "int"), b2 := NumGet(mi, 32, "int"), d := Round(14 * App.dpi / 96)
        x := x - a1 < d ? a1 : a2 - x - an < d ? a2 - an : x, y := y - b1 < d ? b1 : b2 - y - al < d ? b2 - al : y
        x := Max(a1, Min(x, a2 - an)), y := Max(b1, Min(y, b2 - al))
        NumPut("int", x, "int", y, "int", x + an, "int", y + al, l)
        return 1
    }
    static MFin(w, l, m, h) {
        if (h != this.hwnd)
            return
        r := Buffer(16, 0), DllCall("GetWindowRect", "ptr", h, "ptr", r), this.x := NumGet(r, 0, "int"), this.y := NumGet(r, 4, "int"), App.GuardaCfg()
    }
}
; quita medio emoji de las puntas: una expresión regular no acepta caracteres cortados
Sano(s) {
    if (s != "" && (NumGet(StrPtr(s), "ushort") & 0xFC00) = 0xDC00)
        s := SubStr(s, 2)
    if (s != "" && (NumGet(StrPtr(s), (StrLen(s) - 1) * 2, "ushort") & 0xFC00) = 0xD800)
        s := SubStr(s, 1, -1)
    return s
}
