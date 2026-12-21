using System;
using System.IO;
using System.Reflection;
using System.Text;

namespace TouchKeyboard.Diagnostics;

/// <summary>
/// 処理されなかった例外を書き出す。動作の記録（<see cref="TraceLog"/>）と違い、常に有効。
///
/// 落ちたときに原因がどこにも残っていなかった（利用者の報告：「クラッシュしました」）。
/// Windows のイベントログと WER には、例外を包んだ外側のコード（0xc000027b、
/// combase.dll の 0x80070323）しか残らず、どの処理で何の例外が出たかは分からない。
/// 動作の記録は普段は切っているので、そちらには頼れない。
///
/// 書き出し先は %APPDATA%\TouchKeyboard\crash.log。落ちたときにしか書かないので、
/// 普段の動作には影響しない。
/// </summary>
public static class CrashLog
{
    private const long MaxBytes = 1 * 1024 * 1024;

    private static readonly object Gate = new();

    public static string Path { get; } = System.IO.Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "TouchKeyboard", "crash.log");

    /// <param name="source">どの経路で受け取ったか。</param>
    /// <param name="exception">受け取った例外。読めなければ null。</param>
    /// <param name="message">例外とは別に渡された説明（XAML の UnhandledException の Message など）。</param>
    public static void Write(string source, Exception? exception, string? message = null)
    {
        try
        {
            var text = new StringBuilder()
                .Append("===== ")
                .Append(DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff"))
                .Append("  ")
                .Append(source)
                .Append("  版=")
                .Append(Assembly.GetExecutingAssembly().GetName().Version)
                .AppendLine();

            if (!string.IsNullOrEmpty(message)) text.Append("説明: ").AppendLine(message);

            if (exception is not null)
            {
                text.Append("HResult: 0x").AppendLine(exception.HResult.ToString("X8"));
                text.AppendLine(exception.ToString());
            }

            text.AppendLine();

            lock (Gate)
            {
                Directory.CreateDirectory(System.IO.Path.GetDirectoryName(Path)!);

                // 落ち続けたときに肥大しないよう、大きくなっていたら捨てる。
                if (File.Exists(Path) && new FileInfo(Path).Length > MaxBytes) File.Delete(Path);

                File.AppendAllText(Path, text.ToString());
            }

            // 動作の記録が有効なら、前後の流れと並べて見られるようにそちらにも一行残す。
            TraceLog.Write($"処理されなかった例外  {source}  {exception?.GetType().Name}: {exception?.Message}");
        }
        catch (Exception)
        {
            // 書けなくても、落ちる経路をさらに妨げない。
        }
    }
}
