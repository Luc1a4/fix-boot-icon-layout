using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;

public static class DG {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  public struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
    public ushort dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra;
    public uint dmFields;
    public int dmPositionX, dmPositionY;
    public uint dmDisplayOrientation, dmDisplayFixedOutput;
    public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
    public ushort dmLogPixels;
    public uint dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
    public uint dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
  }

  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  public struct DISPLAY_DEVICE {
    public int cb;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
    public int StateFlags;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
  }

  public class DisplayTarget {
    public uint OutputTechnology;
    public bool IsInternal;
    public bool IsExternal;
    public bool TargetAvailable;
    public string FriendlyName;
    public string DevicePath;
    public string Key;
  }

  const uint QDC_ONLY_ACTIVE_PATHS = 2;
  const int DISPLAYCONFIG_DEVICE_INFO_GET_TARGET_NAME = 2;

  [StructLayout(LayoutKind.Sequential)] struct LUID { public uint LowPart; public int HighPart; }
  [StructLayout(LayoutKind.Sequential)] struct DISPLAYCONFIG_PATH_SOURCE_INFO { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint statusFlags; }
  [StructLayout(LayoutKind.Sequential)] struct DISPLAYCONFIG_RATIONAL { public uint Numerator; public uint Denominator; }
  [StructLayout(LayoutKind.Sequential)] struct DISPLAYCONFIG_PATH_TARGET_INFO {
    public LUID adapterId; public uint id; public uint modeInfoIdx; public uint outputTechnology;
    public uint rotation; public uint scaling; public DISPLAYCONFIG_RATIONAL refreshRate;
    public uint scanLineOrdering; [MarshalAs(UnmanagedType.Bool)] public bool targetAvailable; public uint statusFlags;
  }
  [StructLayout(LayoutKind.Sequential)] struct DISPLAYCONFIG_PATH_INFO { public DISPLAYCONFIG_PATH_SOURCE_INFO sourceInfo; public DISPLAYCONFIG_PATH_TARGET_INFO targetInfo; public uint flags; }
  [StructLayout(LayoutKind.Sequential)] struct DISPLAYCONFIG_MODE_INFO { public uint infoType; public uint id; public LUID adapterId; [MarshalAs(UnmanagedType.ByValArray, SizeConst = 48)] public byte[] data; }
  [StructLayout(LayoutKind.Sequential)] struct DISPLAYCONFIG_DEVICE_INFO_HEADER { public int type; public uint size; public LUID adapterId; public uint id; }
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct DISPLAYCONFIG_TARGET_DEVICE_NAME {
    public DISPLAYCONFIG_DEVICE_INFO_HEADER header;
    public uint flags;
    public uint outputTechnology;
    public ushort edidManufactureId;
    public ushort edidProductCodeId;
    public uint connectorInstance;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string monitorFriendlyDeviceName;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string monitorDevicePath;
  }

  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool EnumDisplayDevices(string d, uint i, ref DISPLAY_DEVICE dd, uint f);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool EnumDisplaySettings(string d, int m, ref DEVMODE dm);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int ChangeDisplaySettingsEx(string d, ref DEVMODE dm, IntPtr h, uint f, IntPtr l);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint flags, out uint numPaths, out uint numModes);
  [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint flags, ref uint numPaths, [Out] DISPLAYCONFIG_PATH_INFO[] paths, ref uint numModes, [Out] DISPLAYCONFIG_MODE_INFO[] modes, IntPtr currentTopologyId);
  [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref DISPLAYCONFIG_TARGET_DEVICE_NAME targetName);
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
  [DllImport("kernel32.dll")] static extern bool SetProcessWorkingSetSize(IntPtr proc, IntPtr min, IntPtr max);

  public static void EnableDpiAwareness() {
    try {
      if (SetProcessDpiAwarenessContext(new IntPtr(-4))) return; // DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
    } catch { }
    try { SetProcessDPIAware(); } catch { }
  }

  public static void TrimMemory() {
    try { SetProcessWorkingSetSize(GetCurrentProcess(), new IntPtr(-1), new IntPtr(-1)); } catch { }
  }

  public static DEVMODE New() { DEVMODE m = new DEVMODE(); m.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE)); return m; }
  public static List<DISPLAY_DEVICE> Devices() {
    var l = new List<DISPLAY_DEVICE>();
    for (uint i = 0; i < 16; i++) {
      var d = new DISPLAY_DEVICE(); d.cb = Marshal.SizeOf(typeof(DISPLAY_DEVICE));
      if (!EnumDisplayDevices(null, i, ref d, 0)) break;
      l.Add(d);
    }
    return l;
  }
  public static List<DEVMODE> Modes(string dev) {
    var l = new List<DEVMODE>();
    for (int i = 0; i < 2000; i++) { var m = New(); if (!EnumDisplaySettings(dev, i, ref m)) break; l.Add(m); }
    return l;
  }
  public static DEVMODE Current(string dev) { var m = New(); EnumDisplaySettings(dev, -1, ref m); return m; }

  public static bool IsInternalTech(uint tech) {
    // 6=LVDS, 11=DISPLAYPORT_EMBEDDED (eDP), 13=UDI_EMBEDDED, 0x80000000=INTERNAL
    return tech == 6u || tech == 11u || tech == 13u || tech == 0x80000000u;
  }

  public static List<DisplayTarget> ActiveTargets() {
    var list = new List<DisplayTarget>();
    try {
      uint np, nm;
      if (GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, out np, out nm) != 0 || np == 0) return list;
      var paths = new DISPLAYCONFIG_PATH_INFO[np];
      var modes = new DISPLAYCONFIG_MODE_INFO[nm];
      if (QueryDisplayConfig(QDC_ONLY_ACTIVE_PATHS, ref np, paths, ref nm, modes, IntPtr.Zero) != 0) return list;
      for (int i = 0; i < np; i++) {
        var tn = new DISPLAYCONFIG_TARGET_DEVICE_NAME();
        tn.header.type = DISPLAYCONFIG_DEVICE_INFO_GET_TARGET_NAME;
        tn.header.size = (uint)Marshal.SizeOf(typeof(DISPLAYCONFIG_TARGET_DEVICE_NAME));
        tn.header.adapterId = paths[i].targetInfo.adapterId;
        tn.header.id = paths[i].targetInfo.id;
        string fname = "", dpath = "";
        if (DisplayConfigGetDeviceInfo(ref tn) == 0) {
          fname = (tn.monitorFriendlyDeviceName ?? "").Trim();
          dpath = (tn.monitorDevicePath ?? "").Trim();
        }
        uint tech = paths[i].targetInfo.outputTechnology;
        bool isInt = IsInternalTech(tech);
        string shortId = "";
        if (!string.IsNullOrEmpty(dpath)) {
          string[] parts = dpath.Split('#');
          if (parts.Length >= 2) shortId = parts[1];
        }
        string label = !string.IsNullOrEmpty(fname) ? fname : (!string.IsNullOrEmpty(shortId) ? shortId : ("T" + tech));
        string key = string.Format("{0}|{1}|{2}", label, shortId, tech);
        list.Add(new DisplayTarget {
          OutputTechnology = tech,
          IsInternal = isInt,
          IsExternal = !isInt,
          TargetAvailable = paths[i].targetInfo.targetAvailable,
          FriendlyName = label,
          DevicePath = dpath,
          Key = key
        });
      }
    } catch { }
    return list;
  }
}

// DW: hidden top-level Win32 message loop running on a dedicated thread to catch monitor arrival/removal,
// display topology changes, monitor power on/off, resume from sleep, and session unlock with 0% idle CPU.
public static class DW {
  const uint WM_QUERYENDSESSION = 0x0011;
  const uint WM_ENDSESSION = 0x0016;
  const uint WM_CLOSE = 0x0010;
  const uint WM_DESTROY = 0x0002;
  const uint WM_SETTINGCHANGE = 0x001A;
  const uint WM_DISPLAYCHANGE = 0x007E;
  const uint WM_POWERBROADCAST = 0x0218;
  const uint WM_DEVICECHANGE = 0x0219;
  const uint WM_WTSSESSION_CHANGE = 0x02B1;
  const uint WM_DPICHANGED = 0x02E0;

  static readonly Guid GUID_DEVINTERFACE_MONITOR = new Guid("E6F07B5F-EE97-4A90-B076-33F57BF4EAA7");
  static readonly Guid GUID_CONSOLE_DISPLAY_STATE = new Guid("6FE69556-704A-47A0-8F24-C28D936FDA47");
  static readonly Guid GUID_MONITOR_POWER_ON = new Guid("02731015-4510-4526-99E6-E5A17EBD1AEA");
  static readonly Guid GUID_SESSION_DISPLAY_STATUS = new Guid("2B84C20E-AD23-4DDF-93DB-05FFBD7EFCA5");

  delegate IntPtr WndProcDelegate(IntPtr hwnd, uint msg, UIntPtr wParam, IntPtr lParam);

  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  struct WNDCLASSEX {
    public uint cbSize;
    public uint style;
    public IntPtr lpfnWndProc;
    public int cbClsExtra;
    public int cbWndExtra;
    public IntPtr hInstance;
    public IntPtr hIcon;
    public IntPtr hCursor;
    public IntPtr hbrBackground;
    public string lpszMenuName;
    public string lpszClassName;
    public IntPtr hIconSm;
  }

  [StructLayout(LayoutKind.Sequential)]
  struct MSG {
    public IntPtr hwnd;
    public uint message;
    public UIntPtr wParam;
    public IntPtr lParam;
    public uint time;
    public int pt_x;
    public int pt_y;
  }

  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  struct DEV_BROADCAST_DEVICEINTERFACE {
    public int dbcc_size;
    public int dbcc_devicetype;
    public int dbcc_reserved;
    public Guid dbcc_classguid;
    public char dbcc_name;
  }

  [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string lpModuleName);
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern ushort RegisterClassEx(ref WNDCLASSEX lpwcx);
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateWindowEx(uint exStyle, string className, string windowName, uint style, int x, int y, int w, int h, IntPtr parent, IntPtr menu, IntPtr inst, IntPtr param);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr DefWindowProc(IntPtr hwnd, uint msg, UIntPtr wParam, IntPtr lParam);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetMessage(out MSG msg, IntPtr hwnd, uint min, uint max);
  [DllImport("user32.dll")] static extern bool TranslateMessage(ref MSG msg);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr DispatchMessage(ref MSG msg);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool PostMessage(IntPtr hwnd, uint msg, UIntPtr wParam, IntPtr lParam);
  [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr hwnd);
  [DllImport("user32.dll")] static extern void PostQuitMessage(int exitCode);
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr RegisterDeviceNotification(IntPtr hRecipient, ref DEV_BROADCAST_DEVICEINTERFACE NotificationFilter, uint Flags);
  [DllImport("user32.dll")] static extern bool UnregisterDeviceNotification(IntPtr Handle);
  [DllImport("user32.dll", SetLastError = true)] static extern IntPtr RegisterPowerSettingNotification(IntPtr hRecipient, ref Guid PowerSettingGuid, uint Flags);
  [DllImport("user32.dll")] static extern bool UnregisterPowerSettingNotification(IntPtr Handle);
  [DllImport("wtsapi32.dll", SetLastError = true)] static extern bool WTSRegisterSessionNotification(IntPtr hWnd, uint dwFlags);
  [DllImport("wtsapi32.dll")] static extern bool WTSUnRegisterSessionNotification(IntPtr hWnd);

  static readonly ConcurrentQueue<string> _queue = new ConcurrentQueue<string>();
  static readonly AutoResetEvent _signal = new AutoResetEvent(false);
  static readonly ManualResetEvent _ready = new ManualResetEvent(false);
  static readonly Dictionary<Guid, int> _powerStates = new Dictionary<Guid, int>();
  static WndProcDelegate _wndProc; // pinned static delegate
  static Thread _thread;
  static IntPtr _hwnd = IntPtr.Zero;
  static EventWaitHandle _stopHandle;
  public static volatile bool StopRequested = false;
  public static volatile bool DisplayPowerOn = true;
  public static string InitInfo = "";

  static void Enqueue(string tag) {
    _queue.Enqueue(tag);
    _signal.Set();
  }

  static IntPtr WndProc(IntPtr hwnd, uint msg, UIntPtr wParam, IntPtr lParam) {
    try {
      if (msg == WM_DISPLAYCHANGE) {
        Enqueue("WM_DISPLAYCHANGE");
      } else if (msg == WM_DPICHANGED) {
        Enqueue("WM_DPICHANGED");
      } else if (msg == WM_SETTINGCHANGE) {
        ulong wp = wParam.ToUInt64();
        if (wp == 0x002F || wp == 0x000D || wp == 0x0018 || wp == 0x002A) {
          Enqueue("SPI_LAYOUT_CHANGE");
        }
      } else if (msg == WM_DEVICECHANGE) {
        ulong wp = wParam.ToUInt64();
        if (wp == 0x8000 || wp == 0x8004) {
          if (lParam != IntPtr.Zero && Marshal.ReadInt32(lParam, 4) == 5) { // DBT_DEVTYP_DEVICEINTERFACE
            byte[] gb = new byte[16];
            Marshal.Copy(new IntPtr(lParam.ToInt64() + 12), gb, 0, 16);
            if (new Guid(gb) == GUID_DEVINTERFACE_MONITOR) {
              Enqueue(wp == 0x8000 ? "MONITOR_ARRIVAL" : "MONITOR_REMOVAL");
            }
          }
        } else if (wp == 0x0007) {
          Enqueue("DEVNODES_CHANGED");
        }
      } else if (msg == WM_POWERBROADCAST) {
        ulong wp = wParam.ToUInt64();
        if (wp == 0x0012 || wp == 0x0007) {
          DisplayPowerOn = true;
          Enqueue("POWER_RESUME");
        } else if (wp == 0x8013 && lParam != IntPtr.Zero) {
          byte[] gb = new byte[16];
          Marshal.Copy(lParam, gb, 0, 16);
          Guid g = new Guid(gb);
          int len = Marshal.ReadInt32(lParam, 16);
          if (len >= 4) {
            int val = Marshal.ReadInt32(lParam, 20);
            if (g == GUID_CONSOLE_DISPLAY_STATE || g == GUID_MONITOR_POWER_ON || g == GUID_SESSION_DISPLAY_STATUS) {
              int prev;
              bool had = _powerStates.TryGetValue(g, out prev);
              _powerStates[g] = val;
              if (val == 0) {
                DisplayPowerOn = false;
              } else if (val == 1) {
                DisplayPowerOn = true;
                if (had && prev != 1) Enqueue("DISPLAY_POWER_ON");
              }
            }
          }
        }
      } else if (msg == WM_WTSSESSION_CHANGE) {
        ulong wp = wParam.ToUInt64();
        if (wp == 0x8) Enqueue("SESSION_UNLOCK");
        else if (wp == 0x1) Enqueue("CONSOLE_CONNECT");
        else if (wp == 0x3) Enqueue("REMOTE_CONNECT");
      } else if (msg == WM_QUERYENDSESSION) {
        return new IntPtr(1);
      } else if (msg == WM_ENDSESSION) {
        if (wParam != UIntPtr.Zero) {
          StopRequested = true;
          _signal.Set();
        }
      } else if (msg == WM_CLOSE) {
        DestroyWindow(hwnd);
        return IntPtr.Zero;
      } else if (msg == WM_DESTROY) {
        PostQuitMessage(0);
        return IntPtr.Zero;
      }
    } catch { }
    return DefWindowProc(hwnd, msg, wParam, lParam);
  }

  public static bool Start(string stopEventName) {
    if (_thread != null) return true;
    StopRequested = false;
    _ready.Reset();
    bool createdNew;
    _stopHandle = new EventWaitHandle(false, EventResetMode.ManualReset, stopEventName, out createdNew);
    _stopHandle.Reset();

    _thread = new Thread(() => {
      IntPtr hDev = IntPtr.Zero, hP1 = IntPtr.Zero, hP2 = IntPtr.Zero, hP3 = IntPtr.Zero;
      bool wtsOk = false;
      try {
        _wndProc = new WndProcDelegate(WndProc);
        IntPtr hInst = GetModuleHandle(null);
        string cls = "DisplayGuardWatcher_" + System.Diagnostics.Process.GetCurrentProcess().Id;
        var wc = new WNDCLASSEX();
        wc.cbSize = (uint)Marshal.SizeOf(typeof(WNDCLASSEX));
        wc.lpfnWndProc = Marshal.GetFunctionPointerForDelegate(_wndProc);
        wc.hInstance = hInst;
        wc.lpszClassName = cls;
        RegisterClassEx(ref wc);

        // Hidden top-level window (NOT HWND_MESSAGE) so it receives WM_DISPLAYCHANGE / WM_POWERBROADCAST / WM_SETTINGCHANGE
        _hwnd = CreateWindowEx(0x08000080u, cls, "DisplayGuardWatcher", 0x80000000u, 0, 0, 0, 0, IntPtr.Zero, IntPtr.Zero, hInst, IntPtr.Zero);
        if (_hwnd != IntPtr.Zero) {
          var filter = new DEV_BROADCAST_DEVICEINTERFACE();
          filter.dbcc_size = Marshal.SizeOf(typeof(DEV_BROADCAST_DEVICEINTERFACE));
          filter.dbcc_devicetype = 5;
          filter.dbcc_classguid = GUID_DEVINTERFACE_MONITOR;
          hDev = RegisterDeviceNotification(_hwnd, ref filter, 0);

          Guid g1 = GUID_CONSOLE_DISPLAY_STATE, g2 = GUID_MONITOR_POWER_ON, g3 = GUID_SESSION_DISPLAY_STATUS;
          hP1 = RegisterPowerSettingNotification(_hwnd, ref g1, 0);
          hP2 = RegisterPowerSettingNotification(_hwnd, ref g2, 0);
          hP3 = RegisterPowerSettingNotification(_hwnd, ref g3, 0);
          wtsOk = WTSRegisterSessionNotification(_hwnd, 0);
        }
        InitInfo = string.Format("hwnd={0} dev={1} pwr={2}/{3}/{4} wts={5}",
          _hwnd != IntPtr.Zero, hDev != IntPtr.Zero, hP1 != IntPtr.Zero, hP2 != IntPtr.Zero, hP3 != IntPtr.Zero, wtsOk);
        _ready.Set();

        if (_hwnd != IntPtr.Zero) {
          MSG m;
          while (GetMessage(out m, IntPtr.Zero, 0, 0) > 0) {
            TranslateMessage(ref m);
            DispatchMessage(ref m);
          }
        }
      } catch (Exception ex) {
        InitInfo = "error:" + ex.Message;
        _ready.Set();
      } finally {
        if (wtsOk && _hwnd != IntPtr.Zero) try { WTSUnRegisterSessionNotification(_hwnd); } catch { }
        if (hP3 != IntPtr.Zero) try { UnregisterPowerSettingNotification(hP3); } catch { }
        if (hP2 != IntPtr.Zero) try { UnregisterPowerSettingNotification(hP2); } catch { }
        if (hP1 != IntPtr.Zero) try { UnregisterPowerSettingNotification(hP1); } catch { }
        if (hDev != IntPtr.Zero) try { UnregisterDeviceNotification(hDev); } catch { }
        _hwnd = IntPtr.Zero;
      }
    });
    _thread.IsBackground = true;
    _thread.SetApartmentState(ApartmentState.STA);
    _thread.Start();
    _ready.WaitOne(5000);
    return _hwnd != IntPtr.Zero;
  }

  public static string DrainEvents() {
    var seen = new HashSet<string>();
    var ordered = new List<string>();
    string item;
    while (_queue.TryDequeue(out item)) {
      if (seen.Add(item)) ordered.Add(item);
    }
    return string.Join(",", ordered);
  }

  public static string WaitEvent(int timeoutMs) {
    if (StopRequested) return "STOP";
    string pending = DrainEvents();
    if (!string.IsNullOrEmpty(pending)) return pending;

    WaitHandle[] handles = _stopHandle != null
      ? new WaitHandle[] { _stopHandle, _signal }
      : new WaitHandle[] { _signal };
    int idx = WaitHandle.WaitAny(handles, timeoutMs);
    if (StopRequested || (_stopHandle != null && idx == 0)) {
      StopRequested = true;
      return "STOP";
    }
    if (idx == WaitHandle.WaitTimeout) return "";
    return DrainEvents();
  }

  public static void Stop() {
    StopRequested = true;
    if (_hwnd != IntPtr.Zero) PostMessage(_hwnd, WM_CLOSE, UIntPtr.Zero, IntPtr.Zero);
    _signal.Set();
    if (_thread != null && _thread.IsAlive) _thread.Join(2000);
    _thread = null;
    if (_stopHandle != null) { _stopHandle.Dispose(); _stopHandle = null; }
  }

  public static bool SignalStop(string stopEventName) {
    try {
      EventWaitHandle h;
      if (EventWaitHandle.TryOpenExisting(stopEventName, out h)) {
        using (h) { h.Set(); }
        return true;
      }
    } catch { }
    return false;
  }
}
