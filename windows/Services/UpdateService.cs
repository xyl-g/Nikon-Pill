using System.Net.Http;
using System.Text.Json;

namespace NikonPill.Services;

public sealed record AppUpdateInfo(string VersionTag, string DownloadUrl);

public static class UpdateService
{
    private const string RepoSlug = "xyl-g/Nikon-Pill";
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(8) };

    public static async Task<AppUpdateInfo?> CheckLatestAsync(string currentVersion)
    {
        using var req = new HttpRequestMessage(
            HttpMethod.Get, $"https://api.github.com/repos/{RepoSlug}/releases/latest");
        req.Headers.UserAgent.ParseAdd($"NikonPill/{currentVersion}");
        req.Headers.Accept.ParseAdd("application/vnd.github+json");

        using var resp = await Http.SendAsync(req);
        if (!resp.IsSuccessStatusCode) return null;

        using var doc = JsonDocument.Parse(await resp.Content.ReadAsStringAsync());
        var root = doc.RootElement;
        var tag = root.GetProperty("tag_name").GetString() ?? "";
        var latest = tag.StartsWith('v') ? tag[1..] : tag;
        if (!IsVersionNewer(latest, currentVersion)) return null;

        var url = root.TryGetProperty("html_url", out var h)
            ? h.GetString() ?? $"https://github.com/{RepoSlug}/releases"
            : $"https://github.com/{RepoSlug}/releases";

        if (root.TryGetProperty("assets", out var assets))
        {
            foreach (var asset in assets.EnumerateArray())
            {
                var name = asset.TryGetProperty("name", out var n) ? n.GetString() ?? "" : "";
                if (name.EndsWith(".zip", StringComparison.OrdinalIgnoreCase)
                    && name.Contains("Windows", StringComparison.OrdinalIgnoreCase))
                {
                    url = asset.GetProperty("browser_download_url").GetString() ?? url;
                    break;
                }
            }
        }
        return new AppUpdateInfo(tag, url);
    }

    private static bool IsVersionNewer(string latest, string current)
    {
        static int[] Parse(string s) =>
            s.Split('-')[0].Split('.').Select(p => int.TryParse(p, out var n) ? n : 0).ToArray();
        var l = Parse(latest);
        var c = Parse(current);
        var n = Math.Max(l.Length, c.Length);
        for (int i = 0; i < n; i++)
        {
            var lv = i < l.Length ? l[i] : 0;
            var cv = i < c.Length ? c[i] : 0;
            if (lv != cv) return lv > cv;
        }
        return false;
    }
}
