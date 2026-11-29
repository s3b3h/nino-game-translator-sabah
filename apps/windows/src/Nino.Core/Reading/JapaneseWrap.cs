// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

using System.Globalization;
using Nino.Core.Translation;

namespace Nino.Core.Reading;

/// <summary>
/// Boşluksuz Japonca satır sarma. Japonca harfler (ve tam genişlik noktalama) iki birim, diğerleri bir birim sayılır;
/// <see cref="LineWrap"/>'in 42 birim / 3 satır / en az 0,75 ölçek kuralları aynen geçerlidir. Satır, harfler
/// arasından bölünür (boşluk eklenmez); 、。！？）」 ve küçük kana satır başına, （「 satır sonuna düşmez; Latin harf ve
/// rakam dizileri (ad, ⟦T1⟧, L1) bölünmez; konuşan adı ("NADIA:") ilk satırda kalır.
/// </summary>
public static class JapaneseWrap
{
    // Satır başına gelemeyenler (kinsoku).
    const string NoStart = "、。，．・：；？！ー…‥）」』】〕〉》〙〗’”ゝゞヽヾ々〻ぁぃぅぇぉっゃゅょゎゕゖァィゥェォッャュョヮヵヶ!?),.:;%";

    // Satır sonuna gelemeyenler.
    const string NoEnd = "（「『【〔〈《〘〖‘“(";

    /// <summary>Metinde Japonca harf (hiragana, katakana, kanji) var mı.</summary>
    public static bool Applies(string? text) =>
        !string.IsNullOrEmpty(text) && text.EnumerateRunes().Any(r => TargetLanguages.IsJapaneseLetter(r.Value));

    /// <summary>Geniş (iki birimlik) karakter mi: Japonca harf, CJK noktalama, tam genişlik biçimler.</summary>
    public static bool IsWide(int c) =>
        TargetLanguages.IsJapaneseLetter(c) || c is >= 0x3000 and <= 0x303F or >= 0xFF01 and <= 0xFF60 or >= 0xFFE0 and <= 0xFFE6;

    /// <summary>Metnin birim genişliği.</summary>
    public static int Width(string text) => Elements(text).Sum(ElementWidth);

    /// <summary>Metni sarar; (satırlar <c>\n</c> ile, ölçek). Satır sonu içeren metin aynen kalır.</summary>
    public static (string Text, double Scale) Wrap(string text)
    {
        if (text.Contains('\n')) return (text, 1);
        var e = Elements(text);
        var n = e.Count;
        var prefix = new int[n + 1];
        for (var i = 0; i < n; i++) prefix[i + 1] = prefix[i] + ElementWidth(e[i]);
        var total = prefix[n];
        if (total <= LineWrap.LineChars) return (text, 1);

        var nameEnd = SpeakerEnd(e);
        var cuts = new List<int>();
        for (var p = Math.Max(1, nameEnd + 1); p < n; p++)
            if (CanBreak(e[p - 1], e[p])) cuts.Add(p);
        if (cuts.Count == 0) return (text, 1);

        var scale = Math.Clamp(126.0 / total, LineWrap.MinScale, 1);
        var limit = (int)Math.Floor(LineWrap.LineChars / scale);
        var lines = Math.Min(LineWrap.MaxLines, Math.Max(2, (int)Math.Ceiling((double)total / limit)));
        lines = Math.Min(lines, cuts.Count + 1);

        int Span(int a, int b) => prefix[b] - prefix[a];
        int[]? best = null;
        (int Max, long Squares) bestScore = (int.MaxValue, long.MaxValue);
        void Consider(int[] c)
        {
            var bounds = new[] { 0 }.Concat(c).Append(n).ToArray();
            var widths = Enumerable.Range(0, bounds.Length - 1).Select(k => Span(bounds[k], bounds[k + 1])).ToArray();
            var score = (widths.Max(), widths.Sum(w => (long)w * w));
            if (score.Item1 < bestScore.Max || (score.Item1 == bestScore.Max && score.Item2 < bestScore.Squares))
            {
                bestScore = score;
                best = c;
            }
        }
        if (lines == 2)
            foreach (var c in cuts) Consider([c]);
        else
            for (var i = 0; i < cuts.Count - 1; i++)
                for (var j = i + 1; j < cuts.Count; j++) Consider([cuts[i], cuts[j]]);

        var b = new[] { 0 }.Concat(best!).Append(n).ToArray();
        var result = string.Join("\n", Enumerable.Range(0, b.Length - 1)
            .Select(k => string.Concat(e.Skip(b[k]).Take(b[k + 1] - b[k])).Trim()));
        return (result, scale);
    }

    /// <summary>
    /// Tahmini açgözlü sarma (telefon balonu ölçüsü için): satır başına <paramref name="perLine"/> birim. Döner:
    /// (satır sayısı, en geniş satırın birimi).
    /// </summary>
    public static (int Lines, int Longest) Measure(string text, int perLine)
    {
        var lines = 1;
        var current = 0;
        var longest = 0;
        foreach (var element in Elements(text))
        {
            var w = ElementWidth(element);
            if (current > 0 && current + w > perLine)
            {
                lines++;
                current = 0;
            }
            current += w;
            longest = Math.Max(longest, current);
        }
        return (lines, longest);
    }

    static List<string> Elements(string text)
    {
        var list = new List<string>();
        var it = StringInfo.GetTextElementEnumerator(text);
        while (it.MoveNext()) list.Add((string)it.Current);
        return list;
    }

    static int ElementWidth(string element) => IsWide(char.ConvertToUtf32(element, 0)) ? 2 : 1;

    static bool IsSpace(string element) => char.IsWhiteSpace(element[0]);

    // e[a] ile e[b] arasından bölünebilir mi.
    static bool CanBreak(string before, string after)
    {
        if (IsSpace(after)) return !IsSpace(before);
        if (IsSpace(before)) return !NoStart.Contains(after[0]);
        if (NoStart.Contains(after[0]) || NoEnd.Contains(before[0])) return false;
        var wideBefore = IsWide(char.ConvertToUtf32(before, 0));
        var wideAfter = IsWide(char.ConvertToUtf32(after, 0));
        return wideBefore || wideAfter;
    }

    // Baştaki konuşan adının (Latin harfli, ":" ya da "：" ile biten) bittiği öğe; ad yoksa 0.
    static int SpeakerEnd(List<string> e)
    {
        var limit = Math.Min(e.Count - 1, 24);
        for (var i = 1; i <= limit; i++)
        {
            var s = e[i];
            if (s is ":" or "：")
            {
                if (e.Take(i).Any(x => IsWide(char.ConvertToUtf32(x, 0)))) return 0;
                var end = i;
                while (end + 1 < e.Count && IsSpace(e[end + 1])) end++;
                return end + 1;
            }
        }
        return 0;
    }
}
