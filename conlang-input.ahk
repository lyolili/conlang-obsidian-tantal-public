#Requires AutoHotkey v2.0
#SingleInstance Force

; Proto 单字母方案与 Classic 全拉丁写法输入辅助。
; 由 Windows 启动项在开机后自动运行。
; 脚本长期常驻，对全局所有窗口的输入均生效。
; 输入全拉丁写法后加两个反引号，即可输出对应的单字符形式。
; 例如：th`` -> þ，eu`` -> η。
; 定语从句省略 ψuy 后，先输入单个元音，再输入一个撇号和两个反引号，即可给前一个元音加重音符。
; a/e/w/u/o/η 的重音符是单点；i 的重音符是两点。
; 例如：先输入 eu`` 得到 η，再输入 '`` 得到 η̇。
; 长音有两种输入方式：
; ① 双写元音加两个反引号：aa`` -> ā、22`` -> η̄
; ② 先输入单个元音，再输入连字符和两个反引号：a-`` -> ā，先输入 eu`` 得到 η，再输入 -`` 得到 η̄。
; 鼻化元音先输入单个元音，再输入 hn 和两个反引号，即可给前一个元音加鼻化符。
; 例如：ahn`` -> ã。
; 全局所有窗口均可直接触发转换。
; * 表示输入第二个反引号后立刻触发转换。
; ? 表示允许在词中转换，例如 ath``u -> aþu。

AddStressMark(*) {
    base := GetPreviousBaseChar()
    if !IsStressVowel(base) {
        SendText "'````"
        return
    }

    if (base = "i") {
        SendText Chr(0x0308)
    } else {
        SendText Chr(0x0307)
    }
}

GetPreviousBaseChar() {
    savedClipboard := ClipboardAll()
    A_Clipboard := ""

    Send "+{Left 3}"
    Sleep 30
    Send "^c"
    if ClipWait(0.2) {
        text := A_Clipboard
    } else {
        text := ""
    }
    Send "{Right}"
    A_Clipboard := savedClipboard

    base := ""
    Loop Parse text {
        ch := A_LoopField
        cp := Ord(ch)
        if !(cp >= 0x0300 && cp <= 0x036F) {
            base := ch
        }
    }
    return base
}

IsStressVowel(ch) {
    return ch = "a" || ch = "e" || ch = "i" || ch = "w" || ch = "u" || ch = "o" || ch = "η"
}

ReplaceTypedHotstring(charCount, text) {
    Send "{Backspace " . charCount . "}"
    SendText text
}




; 双写元音加两个反引号 → 长元音（六元音 a e i o u w 及 η）
:B0*?X:aa````::ReplaceTypedHotstring(4, "ā")
:B0*?X:ee````::ReplaceTypedHotstring(4, "ē")
:B0*?X:ii````::ReplaceTypedHotstring(4, "ī")
:B0*?X:oo````::ReplaceTypedHotstring(4, "ō")
:B0*?X:uu````::ReplaceTypedHotstring(4, "ū")
:B0*?X:ww````::ReplaceTypedHotstring(4, "w̄")
:B0*?X:22````::ReplaceTypedHotstring(4, "η̄")

:B0*?X:th````::ReplaceTypedHotstring(4, "þ")
:B0*?X:dh````::ReplaceTypedHotstring(4, "ð")
:B0*?X:dz````::ReplaceTypedHotstring(4, "ζ")
:B0*?X:ts````::ReplaceTypedHotstring(4, "ψ")
:B0*?X:zr````::ReplaceTypedHotstring(4, "ź")
:B0*?X:cr````::ReplaceTypedHotstring(4, "ć")
:B0*?X:dr````::ReplaceTypedHotstring(4, "ɖ")
:B0*?X:tr````::ReplaceTypedHotstring(4, "ʈ")
:B0*?X:zh````::ReplaceTypedHotstring(4, "ź")
:B0*?X:ch````::ReplaceTypedHotstring(4, "ć")
:B0*?X:sh````::ReplaceTypedHotstring(4, "ś")
:B0*?X:sr````::ReplaceTypedHotstring(4, "ś")

:B0*?X:ny````::ReplaceTypedHotstring(4, "ñ")
:B0*?X:nr````::ReplaceTypedHotstring(4, "ń")
:B0*?X:ng````::ReplaceTypedHotstring(4, "ņ")
:B0*?X:hn````::ReplaceTypedHotstring(4, "̃")

:B0*?X:eu````::ReplaceTypedHotstring(4, "η")
:B0*?X:11````::ReplaceTypedHotstring(4, "η")

:*?X:'````::AddStressMark()
:B0*?X:-````::ReplaceTypedHotstring(3, "̄")


