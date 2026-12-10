using System; using System.Runtime.InteropServices; using System.Collections.Generic;
public static class DG {
 [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] public struct DEVMODE {
  [MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)] public string dmDeviceName;
  public ushort dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra; public uint dmFields;
  public int dmPositionX, dmPositionY; public uint dmDisplayOrientation, dmDisplayFixedOutput;
  public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
  [MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)] public string dmFormName;
  public ushort dmLogPixels; public uint dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
  public uint dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight; }
 [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] public struct DISPLAY_DEVICE { public int cb;
  [MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)] public string DeviceName;
  [MarshalAs(UnmanagedType.ByValTStr,SizeConst=128)] public string DeviceString; public int StateFlags;
  [MarshalAs(UnmanagedType.ByValTStr,SizeConst=128)] public string DeviceID;
  [MarshalAs(UnmanagedType.ByValTStr,SizeConst=128)] public string DeviceKey; }
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern bool EnumDisplayDevices(string d,uint i,ref DISPLAY_DEVICE dd,uint f);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern bool EnumDisplaySettings(string d,int m,ref DEVMODE dm);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int ChangeDisplaySettingsEx(string d,ref DEVMODE dm,IntPtr h,uint f,IntPtr l);
 [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
 public static DEVMODE New(){ DEVMODE m=new DEVMODE(); m.dmSize=(ushort)Marshal.SizeOf(typeof(DEVMODE)); return m; }
 public static List<DISPLAY_DEVICE> Devices(){ var l=new List<DISPLAY_DEVICE>(); for(uint i=0;i<16;i++){ var d=new DISPLAY_DEVICE(); d.cb=Marshal.SizeOf(typeof(DISPLAY_DEVICE)); if(!EnumDisplayDevices(null,i,ref d,0)) break; l.Add(d);} return l; }
 public static List<DEVMODE> Modes(string dev){ var l=new List<DEVMODE>(); for(int i=0;i<2000;i++){ var m=New(); if(!EnumDisplaySettings(dev,i,ref m)) break; l.Add(m);} return l; }
 public static DEVMODE Current(string dev){ var m=New(); EnumDisplaySettings(dev,-1,ref m); return m; }
}
