using System.Diagnostics;
using System.Text;
using Microsoft.UI;
using Microsoft.UI.Composition.SystemBackdrops;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Media;
using NikonPill.Services;
using Windows.ApplicationModel.DataTransfer;
using Windows.Graphics;
using Windows.Storage;
using Windows.Storage.Pickers;
using Windows.UI;
using WinRT.Interop;

namespace NikonPill;

public sealed partial class MainWindow : Window
{
    private string _kind = "nfp";
    private ToolkitInfoDto? _toolkit;
    private string _customToolkitDir = "";
    private string _firmwarePath = "";
    private bool _checkPassed;
    private bool _isBusy;
    private bool _isChecking;
    private List<string> _availableFeatures = new() { "video-recording", "log-colour", "still-photo-tools", "raw-precapture" };
    private readonly HashSet<string> _selectedFeatures = new() { "video-recording", "log-colour", "still-photo-tools", "raw-precapture" };
    private readonly Dictionary<string, ToggleButton> _featureButtons = new();
    private readonly StringBuilder _logBuffer = new();

    private string _lastOutputDir = "";
    private string _lastOutputBin = "";
    private string _lastOutputSha = "";
    private string _lastIdentity = "";
    private List<string> _lastFeatures = new();

    private static readonly SolidColorBrush GoldBrush = new(Color.FromArgb(255, 245, 191, 23));
    private static readonly SolidColorBrush OkBrush = new(Color.FromArgb(255, 26, 173, 87));
    private static readonly SolidColorBrush TransparentBrush = new(Colors.Transparent);
    private static readonly SolidColorBrush DimLedBrush = new(Color.FromArgb(64, 255, 255, 255));

    private static readonly Dictionary<string, (string Title, string Desc)> FeatureMeta = new()
    {
        ["video-recording"] = ("视频录制", "开放门 N-RAW 3:2 · ProRes 四档 · H.265 五档码率"),
        ["log-colour"] = ("Log 色彩", "N-Log · S-Log3 · Log3G10 与取景辅助"),
        ["still-photo-tools"] = ("静态拍照", "10-bit SDR HEIF · 4:3 / 2.39:1 / 65:24 裁切 · 像素位移"),
        ["raw-precapture"] = ("RAW 预拍", "C15 / C30 RAW 预拍（FX/DX，HE/HE★）"),
        ["framing"] = ("画面构图", "开放门 3:2 · N-RAW 四档画质 · 反挤压 1.25–2.00x"),
        ["video-quality"] = ("视频品质", "ProRes 四档 + HQ 星标 · H.265 五档码率"),
        ["photo-tools"] = ("拍照工具", "RAW 预拍 C15/C30 · 像素偏移合成"),
    };

    public MainWindow()
    {
        InitializeComponent();
        SystemBackdrop = new MicaBackdrop { Kind = MicaKind.Base };
        ConfigureWindowSize();
        OutputDirBox.Text = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads");
        RefreshToolkit();
        UpdateUiState();
    }

    private void ConfigureWindowSize()
    {
        var hwnd = WindowNative.GetWindowHandle(this);
        var windowId = Win32Interop.GetWindowIdFromWindow(hwnd);
        var appWindow = AppWindow.GetFromWindowId(windowId);
        appWindow.Resize(new SizeInt32(1080, 760));
    }

    private string ResourcesDir => AppContext.BaseDirectory;

    private void RefreshToolkit()
    {
        var explicitRoot = string.IsNullOrEmpty(_customToolkitDir) ? null : _customToolkitDir;
        _toolkit = RustBridge.DetectToolkit(_kind, explicitRoot, ResourcesDir);
        PickToolkitBtn.Visibility = _toolkit.Mode == "bundled" ? Visibility.Collapsed : Visibility.Visible;

        if (_toolkit.Ok)
        {
            var notes = _toolkit.Notes is { Count: > 0 } ? string.Join(" · ", _toolkit.Notes) : "引擎就绪";
            ToolkitStatusText.Text = (_toolkit.Ready == true ? "● " : "⚠ ") + notes;
        }
        else
        {
            ToolkitStatusText.Text = "⚠ " + (_toolkit.Error ?? "工具包未就绪");
        }

        if (_kind == "nfp" && _toolkit.Features is { Count: > 0 })
        {
            _availableFeatures = _toolkit.Features;
            _selectedFeatures.Clear();
            foreach (var f in _availableFeatures) _selectedFeatures.Add(f);
        }

        RebuildFeatureCards();
        UpdateSchemeVisuals();
        UpdateUiState();
    }

    private void UpdateSchemeVisuals()
    {
        var isNfp = _kind == "nfp";
        var isV71 = _kind == "fenestra-v71";
        var isPipa = _kind == "fenestra";
        NfpActiveBar.Background = isNfp ? GoldBrush : TransparentBrush;
        FenestraV71ActiveBar.Background = isV71 ? GoldBrush : TransparentBrush;
        FenestraActiveBar.Background = isPipa ? GoldBrush : TransparentBrush;
        FeaturesCard.Visibility = isNfp ? Visibility.Visible : Visibility.Collapsed;
        FenestraV71ShowcaseCard.Visibility = isV71 ? Visibility.Visible : Visibility.Collapsed;
        FenestraShowcaseCard.Visibility = isPipa ? Visibility.Visible : Visibility.Collapsed;
        VersionFieldPanel.Visibility = isPipa ? Visibility.Collapsed : Visibility.Visible;
        TagFieldPanel.Visibility = isPipa ? Visibility.Collapsed : Visibility.Visible;
        StageTitleText.Text = isNfp
            ? "NikonFirmwarePatch 组合工作台"
            : (isV71 ? "Fenestra-YCX81 · V71.7-r7 全家桶工作台" : "Fenestra-PIPA12344 · cold-retry3 基线工作台");
        StageSubtitleText.Text = isNfp
            ? "自由勾选功能组并指定相机菜单版本号，离线构建与独立字节级校验一体完成"
            : (isV71
                ? "集成实时 3D LUT、CEVA-XM6 硬件 DSP、实况照片、C64 与重定位 NFP v0.5.1，自动导出 FENESTRA/ 6 文件"
                : "一键应用 PIPA12344 r10 官方 cold-retry3.fxpatch，产物自动比对官方基线 SHA-256");
        OutputSectionTitle.Text = isPipa ? "保存位置" : "版本身份与输出";
        BuildBtn.Content = isPipa ? "应用 Fenestra-PIPA12344" : (isV71 ? "构建 Fenestra-YCX81" : "构建固件");
    }

    private void RebuildFeatureCards()
    {
        FeaturesGrid.Children.Clear();
        FeaturesGrid.RowDefinitions.Clear();
        _featureButtons.Clear();

        var rows = (_availableFeatures.Count + 1) / 2;
        for (int r = 0; r < rows; r++)
            FeaturesGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        for (int i = 0; i < _availableFeatures.Count; i++)
        {
            var key = _availableFeatures[i];
            var (title, desc) = FeatureMeta.TryGetValue(key, out var m) ? m : (key, "上游功能组");

            var panel = new StackPanel { Spacing = 5 };
            panel.Children.Add(new TextBlock { Text = title, FontSize = 14, FontWeight = Microsoft.UI.Text.FontWeights.Bold });
            panel.Children.Add(new TextBlock
            {
                Text = desc,
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
                Opacity = 0.72
            });

            var btn = new ToggleButton
            {
                Content = panel,
                IsChecked = _selectedFeatures.Contains(key),
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Left,
                Padding = new Thickness(14, 12, 14, 12),
                CornerRadius = new CornerRadius(11),
                Tag = key
            };
            btn.Click += FeatureToggle_Click;

            Grid.SetRow(btn, i / 2);
            Grid.SetColumn(btn, i % 2);
            FeaturesGrid.Children.Add(btn);
            _featureButtons[key] = btn;
        }
    }

    private void FeatureToggle_Click(object sender, RoutedEventArgs e)
    {
        if (sender is ToggleButton tb && tb.Tag is string key)
        {
            if (tb.IsChecked == true) _selectedFeatures.Add(key);
            else _selectedFeatures.Remove(key);
            UpdateUiState();
        }
    }

    private void SelectAllBtn_Click(object sender, RoutedEventArgs e)
    {
        foreach (var (k, b) in _featureButtons)
        {
            _selectedFeatures.Add(k);
            b.IsChecked = true;
        }
        UpdateUiState();
    }

    private void SelectNoneBtn_Click(object sender, RoutedEventArgs e)
    {
        _selectedFeatures.Clear();
        foreach (var b in _featureButtons.Values) b.IsChecked = false;
        UpdateUiState();
    }

    private void NfpSchemeBtn_Click(object sender, RoutedEventArgs e) => SwitchKind("nfp");
    private void FenestraV71SchemeBtn_Click(object sender, RoutedEventArgs e) => SwitchKind("fenestra-v71");
    private void FenestraSchemeBtn_Click(object sender, RoutedEventArgs e) => SwitchKind("fenestra");

    private void SwitchKind(string next)
    {
        if (_isBusy || _kind == next) return;
        _kind = next;
        _customToolkitDir = "";
        _checkPassed = false;
        CheckErrorBar.IsOpen = false;
        ResultCard.Visibility = Visibility.Collapsed;
        RefreshToolkit();
        if (!string.IsNullOrEmpty(_firmwarePath) && _toolkit?.Ready == true)
            RunCheck();
    }

    private async void PickToolkitBtn_Click(object sender, RoutedEventArgs e)
    {
        var picker = new FolderPicker();
        picker.FileTypeFilter.Add("*");
        InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));
        var folder = await picker.PickSingleFolderAsync();
        if (folder is not null)
        {
            _customToolkitDir = folder.Path;
            RefreshToolkit();
            if (!string.IsNullOrEmpty(_firmwarePath) && _toolkit?.Ready == true)
                RunCheck();
        }
    }

    private async void PickFirmwareBtn_Click(object sender, RoutedEventArgs e)
    {
        var picker = new FileOpenPicker();
        picker.FileTypeFilter.Add(".bin");
        picker.FileTypeFilter.Add("*");
        InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));
        var file = await picker.PickSingleFileAsync();
        if (file is not null)
            SetFirmware(file.Path);
    }

    private async void PickOutputBtn_Click(object sender, RoutedEventArgs e)
    {
        var picker = new FolderPicker();
        picker.FileTypeFilter.Add("*");
        InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));
        var folder = await picker.PickSingleFolderAsync();
        if (folder is not null)
        {
            OutputDirBox.Text = folder.Path;
            UpdateUiState();
        }
    }

    private void Root_DragOver(object sender, DragEventArgs e)
    {
        if (e.DataView.Contains(StandardDataFormats.StorageItems))
            e.AcceptedOperation = DataPackageOperation.Copy;
    }

    private async void Root_Drop(object sender, DragEventArgs e)
    {
        if (!e.DataView.Contains(StandardDataFormats.StorageItems)) return;
        var items = await e.DataView.GetStorageItemsAsync();
        foreach (var item in items)
        {
            if (item is StorageFile f && f.Path.EndsWith(".bin", StringComparison.OrdinalIgnoreCase))
            {
                SetFirmware(f.Path);
                break;
            }
        }
    }

    private void SetFirmware(string path)
    {
        if (!File.Exists(path)) return;
        _firmwarePath = path;
        var info = new FileInfo(path);
        FirmwareNameText.Text = info.Name;
        FirmwareMetaText.Text = $"{info.Length / 1048576.0:F1} MB · 校验中…";
        _checkPassed = false;
        CheckErrorBar.IsOpen = false;
        ResultCard.Visibility = Visibility.Collapsed;
        RecheckBtn.IsEnabled = true;
        RunCheck();
    }

    private void RecheckBtn_Click(object sender, RoutedEventArgs e) => RunCheck();

    private void RunCheck()
    {
        if (string.IsNullOrEmpty(_firmwarePath) || string.IsNullOrEmpty(_toolkit?.Root)) return;
        _isChecking = true;
        _checkPassed = false;
        CheckErrorBar.IsOpen = false;
        UpdateUiState();

        var kind = _kind;
        var root = _toolkit.Root;
        var fw = _firmwarePath;
        var sizeMb = new FileInfo(fw).Length / 1048576.0;

        _ = Task.Run(() =>
        {
            var res = RustBridge.CheckFirmware(kind, root, fw, (lvl, msg) =>
                DispatcherQueue.TryEnqueue(() => AppendLog(lvl, msg)));
            DispatcherQueue.TryEnqueue(() =>
            {
                _isChecking = false;
                if (res.Ok && res.Compatible == true)
                {
                    _checkPassed = true;
                    CheckErrorBar.IsOpen = false;
                    FirmwareMetaText.Text = $"{sizeMb:F1} MB · C {res.Identity ?? "03.11"} 通过";
                }
                else
                {
                    _checkPassed = false;
                    FirmwareMetaText.Text = $"{sizeMb:F1} MB · 校验失败";
                    CheckErrorBar.Message =
                        $"期望：{Abbrev(res.ExpectedSha256)}（官方 Z8 C 3.11）\n实际：{Abbrev(res.ActualSha256)}\n{res.Error}";
                    CheckErrorBar.IsOpen = true;
                }
                UpdateUiState();
            });
        });
    }

    private void IdentityBox_TextChanged(object sender, TextChangedEventArgs e) => UpdateUiState();

    private void BuildBtn_Click(object sender, RoutedEventArgs e)
    {
        if (_isBusy || string.IsNullOrEmpty(_toolkit?.Root)) return;
        _isBusy = true;
        ResultCard.Visibility = Visibility.Collapsed;
        UpdateUiState();

        var kind = _kind;
        var root = _toolkit.Root;
        var fw = _firmwarePath;
        var features = kind == "fenestra-v71"
            ? new List<string> { "live-filmsim" }
            : (kind == "fenestra" ? new List<string>() : _availableFeatures.Where(f => _selectedFeatures.Contains(f)).ToList());
        var ver = VersionBox.Text.Trim();
        var tag = TagBox.Text.Trim();
        var outDir = OutputDirBox.Text.Trim();
        var patchFile = _toolkit.PatchFile;

        _ = Task.Run(() =>
        {
            var res = RustBridge.BuildFirmware(kind, root, fw, features, ver, tag, outDir, patchFile,
                (lvl, msg) => DispatcherQueue.TryEnqueue(() => AppendLog(lvl, msg)));
            DispatcherQueue.TryEnqueue(() =>
            {
                _isBusy = false;
                if (res.Cancelled == true)
                {
                    UpdateUiState();
                    return;
                }
                if (res.Ok)
                {
                    _lastOutputDir = res.OutputDir ?? outDir;
                    _lastOutputBin = res.OutputBin ?? "";
                    _lastOutputSha = res.OutputSha256 ?? "";
                    _lastIdentity = res.OutputIdentity ?? "";
                    _lastFeatures = kind == "fenestra" ? new List<string> { "cold-retry3 基线" } : features;
                    var passed = res.VerifyStatus is "PASS" or "BASELINE_MATCH";
                    ResultTitleText.Text = passed
                        ? "✓ 构建完成 · 独立校验 PASS"
                        : $"构建完成 · 校验状态：{res.VerifyStatus}";
                    ResultDetailText.Text =
                        $"输出：{_lastOutputBin}\nSHA-256：{_lastOutputSha}\n身份：{_lastIdentity} · 功能：{string.Join(", ", _lastFeatures)}";
                    ResultCard.Visibility = Visibility.Visible;
                }
                UpdateUiState();
            });
        });
    }

    private void ReverifyBtn_Click(object sender, RoutedEventArgs e)
    {
        if (_isBusy || string.IsNullOrEmpty(_lastOutputBin) || string.IsNullOrEmpty(_toolkit?.Root)) return;
        _isBusy = true;
        UpdateUiState();

        var kind = _kind;
        var root = _toolkit.Root;
        var fw = _firmwarePath;
        var outBin = _lastOutputBin;
        var features = _lastFeatures;
        var ver = VersionBox.Text.Trim();
        var tag = TagBox.Text.Trim();

        _ = Task.Run(() =>
        {
            var res = RustBridge.VerifyFirmware(kind, root, fw, outBin, features, ver, tag,
                (lvl, msg) => DispatcherQueue.TryEnqueue(() => AppendLog(lvl, msg)));
            DispatcherQueue.TryEnqueue(() =>
            {
                _isBusy = false;
                ResultTitleText.Text = res.Passed == true
                    ? "✓ 构建完成 · 独立校验 PASS"
                    : $"构建完成 · 校验状态：{res.Status}";
                UpdateUiState();
            });
        });
    }

    private void CancelBtn_Click(object sender, RoutedEventArgs e) => RustBridge.CancelCurrentTask();

    private void OpenOutputBtn_Click(object sender, RoutedEventArgs e)
    {
        if (!string.IsNullOrEmpty(_lastOutputDir) && Directory.Exists(_lastOutputDir))
            Process.Start(new ProcessStartInfo("explorer.exe", _lastOutputDir) { UseShellExecute = true });
    }

    private void CopyShaBtn_Click(object sender, RoutedEventArgs e)
    {
        if (string.IsNullOrEmpty(_lastOutputSha)) return;
        var dp = new DataPackage();
        dp.SetText(_lastOutputSha);
        Clipboard.SetContent(dp);
    }

    private void CopyLogBtn_Click(object sender, RoutedEventArgs e)
    {
        var dp = new DataPackage();
        dp.SetText(_logBuffer.ToString());
        Clipboard.SetContent(dp);
    }

    private void ClearLogBtn_Click(object sender, RoutedEventArgs e)
    {
        _logBuffer.Clear();
        LogTextBlock.Text = "";
    }

    private void AppendLog(int level, string msg)
    {
        var prefix = level switch { 1 => "PASS", 2 => "WARN", 3 => "ERR ", _ => "INFO" };
        _logBuffer.AppendLine($"[{prefix}] {DateTime.Now:HH:mm:ss}  {msg}");
        LogTextBlock.Text = _logBuffer.ToString();
        LogScrollViewer.ChangeView(null, LogScrollViewer.ScrollableHeight, null);
    }

    private void UpdateUiState()
    {
        var isPipa = _kind == "fenestra";
        var isV71 = _kind == "fenestra-v71";
        var isNfp = _kind == "nfp";
        var verText = VersionBox.Text.Trim();
        var tagText = TagBox.Text.Trim();
        var id = RustBridge.ValidateIdentity(verText, tagText);

        FeatureCountText.Text = $"已选 {_selectedFeatures.Count} / {_availableFeatures.Count}";

        // Update Z8 Top-LCD readout
        LcdVersionText.Text = isPipa ? "C 03.11" : (id.VersionOk ? $"C {verText}" : "C --.--");
        LcdGroupText.Text = isPipa ? "WLM BASE" : (isV71 ? "V71.7-r7" : $"{_selectedFeatures.Count}/{_availableFeatures.Count} GRP");
        LcdFileText.Text = isPipa
            ? "Z_8_0311-cold-retry3.bin"
            : (!string.IsNullOrEmpty(id.OutputFilename) ? id.OutputFilename : "Z_8_NNNN.bin");
        LcdTagText.Text = isPipa ? "" : (string.IsNullOrEmpty(tagText) ? "--" : tagText);

        var outText = OutputDirBox.Text.Trim();
        if (string.IsNullOrEmpty(outText))
            OutputPreviewText.Text = "输出预览：尚未选择目录";
        else if (isPipa)
            OutputPreviewText.Text = $"输出预览：{Path.Combine(outText, "Z_8_0311-cold-retry3.bin")}";
        else if (id.VersionOk && !string.IsNullOrEmpty(id.OutputFilename))
            OutputPreviewText.Text = $"输出预览：{outText}\\v{verText}-{tagText}_<时间戳>\\{id.OutputFilename}" + (isV71 ? " + FENESTRA/ (6 文件)" : "");
        else
            OutputPreviewText.Text = "输出预览：填写有效版本号（NN.NN）后显示";

        var reasons = new List<string>();
        if (_toolkit?.Ok != true || _toolkit.Ready != true) reasons.Add("工具包未就绪");
        if (string.IsNullOrEmpty(_firmwarePath)) reasons.Add("请选择原厂 Z_8_0311.bin");
        else if (_isChecking) reasons.Add("正在校验固件…");
        else if (!_checkPassed) reasons.Add("固件校验未通过");

        if (isNfp && _selectedFeatures.Count == 0) reasons.Add("至少选择 1 个功能组");
        if (!isPipa)
        {
            if (!id.VersionOk) reasons.Add("版本号需为 NN.NN");
            if (!id.TagOk) reasons.Add("tag 需为小写字母+数字");
        }
        if (string.IsNullOrEmpty(outText)) reasons.Add("请选择保存目录");

        var canBuild = !_isBusy && !_isChecking && reasons.Count == 0;
        LcdLed.Fill = canBuild ? OkBrush : (_isBusy ? GoldBrush : DimLedBrush);

        BusyRing.IsActive = _isBusy || _isChecking;
        BusyRing.Visibility = (_isBusy || _isChecking) ? Visibility.Visible : Visibility.Collapsed;
        CancelBtn.Visibility = _isBusy ? Visibility.Visible : Visibility.Collapsed;
        BuildBtn.Visibility = _isBusy ? Visibility.Collapsed : Visibility.Visible;
        BuildBtn.IsEnabled = canBuild;
        ReadyHintText.Text = _isBusy
            ? "正在后台构建并校验固件…"
            : (reasons.Count == 0 ? "一切就绪，可立即离线构建" : string.Join(" · ", reasons));
        HeaderStatusText.Text = _isBusy ? "构建中" : (_isChecking ? "校验固件中" : (_checkPassed ? "固件已就绪" : "等待原厂固件"));
    }

    private static string Abbrev(string? h) =>
        string.IsNullOrEmpty(h) ? "—" : (h.Length <= 18 ? h : $"{h[..10]}…{h[^6..]}");
}
