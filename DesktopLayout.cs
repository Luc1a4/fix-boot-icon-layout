using System; using System.Runtime.InteropServices; using System.Text; using System.Collections.Generic; using System.Threading;
public static class DL {
 public delegate bool EnumProc(IntPtr h, IntPtr l);
 [DllImport("user32.dll")] static extern IntPtr FindWindow(string c,string t);
 [DllImport("user32.dll")] static extern IntPtr FindWindowEx(IntPtr p,IntPtr a,string c,string t);
 [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p,IntPtr l);
 [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h,int m,IntPtr w,IntPtr l);
 [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr h);
 [DllImport("user32.dll")] static extern int GetWindowThreadProcessId(IntPtr h,out int pid);
 [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h,uint f);
 [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr m,int t,out uint x,out uint y);
 [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint a,bool i,int pid);
 [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
 [DllImport("kernel32.dll")] static extern IntPtr VirtualAllocEx(IntPtr p,IntPtr a,UIntPtr s,uint t,uint pr);
 [DllImport("kernel32.dll")] static extern bool VirtualFreeEx(IntPtr p,IntPtr a,UIntPtr s,uint t);
 [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr p,IntPtr a,byte[] b,int n,out IntPtr r);
 [DllImport("kernel32.dll")] static extern bool WriteProcessMemory(IntPtr p,IntPtr a,byte[] b,int n,out IntPtr r);
 public static IntPtr Hwnd(){
   IntPtr res=IntPtr.Zero;
   EnumProc cb=(h,l)=>{ IntPtr d=FindWindowEx(h,IntPtr.Zero,"SHELLDLL_DefView",null); if(d!=IntPtr.Zero){ IntPtr lv=FindWindowEx(d,IntPtr.Zero,"SysListView32",null); if(lv!=IntPtr.Zero){res=lv; return false;} } return true; };
   EnumWindows(cb,IntPtr.Zero);
   return res; }
 public static int[] Spacing(IntPtr lv){ int s=(int)SendMessage(lv,0x1033,IntPtr.Zero,IntPtr.Zero); return new int[]{ s&0xffff, (s>>16)&0xffff }; }
 public static void SetSpacing(IntPtr lv,int cx,int cy){ SendMessage(lv,0x1035,IntPtr.Zero,(IntPtr)((cy<<16)|(cx&0xffff))); }
 public static int Count(IntPtr lv){ return (int)SendMessage(lv,0x1004,IntPtr.Zero,IntPtr.Zero); }
 public static int WindowDpi(IntPtr lv){ return (int)GetDpiForWindow(lv); }
 public static int MonitorDpi(IntPtr lv){ uint x,y; IntPtr m=MonitorFromWindow(lv,2); if(GetDpiForMonitor(m,0,out x,out y)!=0) return 0; return (int)x; }
 // Fast check of actual icon grid pitch (minPositiveDx, minPositiveDy) without reading item labels
 public static int[] ActualStep(IntPtr lv){
   int n=Count(lv); if(n<2) return new int[]{0,0};
   int pid; GetWindowThreadProcessId(lv,out pid);
   IntPtr hp=OpenProcess(0x0008|0x0010|0x0020,false,pid); if(hp==IntPtr.Zero) return new int[]{0,0};
   var xs=new SortedSet<int>();
   var byCol=new Dictionary<int,List<int>>();
   try{
     IntPtr mem=VirtualAllocEx(hp,IntPtr.Zero,(UIntPtr)64,0x3000,0x04); if(mem==IntPtr.Zero) return new int[]{0,0};
     byte[] z=new byte[8]; byte[] pb=new byte[8]; IntPtr w;
     for(int i=0;i<n;i++){
       WriteProcessMemory(hp,mem,z,8,out w);
       if(SendMessage(lv,0x1010,(IntPtr)i,mem)==IntPtr.Zero) continue;
       ReadProcessMemory(hp,mem,pb,8,out w);
       int x=BitConverter.ToInt32(pb,0), y=BitConverter.ToInt32(pb,4);
       xs.Add(x);
       List<int> ys; if(!byCol.TryGetValue(x,out ys)){ ys=new List<int>(); byCol[x]=ys; }
       ys.Add(y);
     }
     VirtualFreeEx(hp,mem,UIntPtr.Zero,0x8000);
   } finally { CloseHandle(hp); }
   int minDx=0, prevX=int.MinValue;
   foreach(int x in xs){
     if(prevX!=int.MinValue){ int d=x-prevX; if(d>10 && (minDx==0 || d<minDx)) minDx=d; }
     prevX=x;
   }
   int minDy=0;
   foreach(var kv in byCol){
     var ys=kv.Value; if(ys.Count<2) continue;
     ys.Sort();
     for(int i=1;i<ys.Count;i++){ int d=ys[i]-ys[i-1]; if(d>10 && (minDy==0 || d<minDy)) minDy=d; }
   }
   return new int[]{minDx,minDy};
 }
 // returns "name|x|y" per item
 public static List<string> Dump(IntPtr lv){
   var res=new List<string>(); int pid; GetWindowThreadProcessId(lv,out pid);
   IntPtr hp=OpenProcess(0x0008|0x0010|0x0020,false,pid); if(hp==IntPtr.Zero) return res;
   try{
     IntPtr mem=VirtualAllocEx(hp,IntPtr.Zero,(UIntPtr)4096,0x3000,0x04); if(mem==IntPtr.Zero) return res;
     int n=Count(lv);
     for(int i=0;i<n;i++){
       // POINT at mem+0 ; LVITEMW at mem+64 ; text buffer at mem+256
       IntPtr w; byte[] z=new byte[8]; WriteProcessMemory(hp,mem,z,8,out w);
       SendMessage(lv,0x1010,(IntPtr)i,mem);
       byte[] pb=new byte[8]; ReadProcessMemory(hp,mem,pb,8,out w); int x=BitConverter.ToInt32(pb,0), y=BitConverter.ToInt32(pb,4);
       byte[] it=new byte[96]; BitConverter.GetBytes(1).CopyTo(it,0); BitConverter.GetBytes(i).CopyTo(it,4);
       BitConverter.GetBytes((long)(mem.ToInt64()+256)).CopyTo(it,24); BitConverter.GetBytes(260).CopyTo(it,32);
       WriteProcessMemory(hp,(IntPtr)(mem.ToInt64()+64),it,96,out w);
       SendMessage(lv,0x1073,(IntPtr)i,(IntPtr)(mem.ToInt64()+64));
       byte[] tb=new byte[520]; ReadProcessMemory(hp,(IntPtr)(mem.ToInt64()+256),tb,520,out w);
       string name=Encoding.Unicode.GetString(tb); int z0=name.IndexOf('\0'); if(z0>=0) name=name.Substring(0,z0);
       res.Add(name+"|"+x+"|"+y);
     }
     VirtualFreeEx(hp,mem,UIntPtr.Zero,0x8000);
   } finally { CloseHandle(hp); }
   return res; }
}

// DV: talks to the desktop's IFolderView2 (same thing View > icon size & Sort by do), without restarting Explorer.
public static class DV {
 [StructLayout(LayoutKind.Sequential)] public struct PROPERTYKEY { public Guid fmtid; public uint pid; }
 [StructLayout(LayoutKind.Sequential)] public struct SORTCOLUMN { public PROPERTYKEY propkey; public int direction; }
 [ComImport, Guid("6d5140c1-7436-11ce-8034-00aa006009fa"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IServiceProvider {
   [PreserveSig] int QueryService(ref Guid g, ref Guid r, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
 [ComImport, Guid("000214E2-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IShellBrowser {
   void p1(); void p2(); void p3(); void p4(); void p5(); void p6(); void p7(); void p8(); void p9(); void p10(); void p11(); void p12();
   [PreserveSig] int QueryActiveShellView([MarshalAs(UnmanagedType.IUnknown)] out object v); }
 [ComImport, Guid("1af3a467-214f-4298-908e-06b03e0b39f9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IFolderView2 {
   void GetCurrentViewMode(out int m); void SetCurrentViewMode(int m); void GetFolder(ref Guid r,[MarshalAs(UnmanagedType.IUnknown)] out object o);
   void Item(int i, out IntPtr p); void ItemCount(uint f, out int c); void Items(uint f, ref Guid r,[MarshalAs(UnmanagedType.IUnknown)] out object o);
   void GetSelectionMarkedItem(out int i); void GetFocusedItem(out int i); void GetItemPosition(IntPtr pidl, out long pt); void GetSpacing(out long pt); void GetDefaultSpacing(out long pt);
   void GetAutoArrange(); void SelectItem(int i, uint f); void SelectAndPositionItems(uint c, IntPtr pidls, IntPtr pts, uint f);
   void SetGroupBy(IntPtr k, bool a); void GetGroupBy(IntPtr k, out bool a); void SetViewProperty(IntPtr p, IntPtr k, IntPtr v); void GetViewProperty(IntPtr p, IntPtr k, IntPtr v);
   void SetTileViewProperties(IntPtr p, IntPtr s); void SetExtendedTileViewProperties(IntPtr p, IntPtr s); void SetText(int t, IntPtr s); void SetCurrentFolderFlags(uint m, uint f); void GetCurrentFolderFlags(out uint f);
   [PreserveSig] int GetSortColumnCount(out int c);
   [PreserveSig] int SetSortColumns([In, MarshalAs(UnmanagedType.LPArray)] SORTCOLUMN[] c, int n);
   [PreserveSig] int GetSortColumns([Out, MarshalAs(UnmanagedType.LPArray)] SORTCOLUMN[] c, int n);
   void GetItem(int i, ref Guid r, [MarshalAs(UnmanagedType.IUnknown)] out object o);
   void GetVisibleItem(int s, bool b, out int i); void GetSelectedItem(int s, out int i); void GetSelection(bool v, [MarshalAs(UnmanagedType.IUnknown)] out object o); void GetSelectionState(IntPtr pidl, out uint f);
   void InvokeVerbOnSelection(IntPtr v); void SetViewModeAndIconSize(int mode, int size); void GetViewModeAndIconSize(out int mode, out int size);
 }
 static IFolderView2 View(object disp){
   var sp=(IServiceProvider)disp; Guid sid=new Guid("4C96BE40-915C-11CF-99D3-00AA004AE837"); Guid rid=new Guid("000214E2-0000-0000-C000-000000000046"); object o;
   if(sp.QueryService(ref sid, ref rid, out o)!=0) throw new Exception("QueryService");
   object v; if(((IShellBrowser)o).QueryActiveShellView(out v)!=0) throw new Exception("QueryActiveShellView");
   return (IFolderView2)v; }
 public static int[] Get(object disp){ int m,s; View(disp).GetViewModeAndIconSize(out m,out s); return new int[]{m,s}; }
 public static void Set(object disp,int mode,int size){ View(disp).SetViewModeAndIconSize(mode,size); }
 public static uint Flags(object disp){ uint f; View(disp).GetCurrentFolderFlags(out f); return f; }

 // Serializes active IFolderView2 sort columns as "guid|pid|dir;..."
 public static string GetSort(object disp){
   var fv=View(disp); int cnt;
   if(fv.GetSortColumnCount(out cnt)!=0 || cnt<=0) return "";
   var cols=new SORTCOLUMN[cnt];
   if(fv.GetSortColumns(cols,cnt)!=0) return "";
   var parts=new List<string>(cnt);
   for(int i=0;i<cnt;i++) parts.Add(string.Format("{0}|{1}|{2}",cols[i].propkey.fmtid.ToString("D"),cols[i].propkey.pid,cols[i].direction));
   return string.Join(";",parts);
 }

 // Re-applies serialized sort columns. When forceResort=true and Explorer already reports the same sort,
 // briefly flips direction first so Explorer genuinely re-sorts visually displaced icons.
 public static bool SetSort(object disp,string spec,bool forceResort){
   if(string.IsNullOrEmpty(spec)) return false;
   var entries=spec.Split(new char[]{';'},StringSplitOptions.RemoveEmptyEntries);
   var cols=new List<SORTCOLUMN>();
   foreach(var e in entries){
     var p=e.Split('|'); if(p.Length!=3) continue;
     Guid g; uint pid; int dir;
     if(Guid.TryParse(p[0],out g) && uint.TryParse(p[1],out pid) && int.TryParse(p[2],out dir) && (dir==1 || dir==-1)){
       cols.Add(new SORTCOLUMN{ propkey=new PROPERTYKEY{ fmtid=g, pid=pid }, direction=dir });
     }
   }
   if(cols.Count==0) return false;
   var fv=View(disp);
   var arr=cols.ToArray();
   if(forceResort){
     string cur=GetSort(disp);
     if(string.Equals(cur,spec,StringComparison.OrdinalIgnoreCase)){
       var flip=(SORTCOLUMN[])arr.Clone();
       flip[0].direction = -flip[0].direction;
       fv.SetSortColumns(flip,flip.Length);
       Thread.Sleep(80);
     }
   }
   return fv.SetSortColumns(arr,arr.Length)==0;
 }

 public static string SortLabel(string spec){
   if(string.IsNullOrEmpty(spec)) return "none";
   var first=spec.Split(';')[0].Split('|');
   if(first.Length!=3) return spec;
   string g=first[0].ToLowerInvariant(), pid=first[1], dir=(first[2]=="-1"?"desc":"asc");
   if(g=="b725f130-47ef-101a-a5f1-02608c9eebac"){
     if(pid=="10") return "Name:" + dir;
     if(pid=="14") return "DateModified:" + dir;
     if(pid=="12") return "Size:" + dir;
     if(pid=="4") return "Type:" + dir;
   }
   return g.Substring(0,8) + ":" + pid + ":" + dir;
 }
}
