using System;
using System.Runtime.InteropServices;

internal static class WindowsFolderDialog
{
    private const uint PickFolders = 0x20;
    private const uint ForceFileSystem = 0x40;
    private const uint FileSystemPath = 0x80058000;
    private const int Cancelled = unchecked((int)0x800704C7);

    internal static string Choose()
    {
        var classId = new Guid("DC1C5A9C-E88A-4DDE-A5A1-60F82A20AEF7");
        var dialog = (FileDialog)Activator.CreateInstance(Type.GetTypeFromCLSID(classId, true));
        try
        {
            uint options;
            dialog.GetOptions(out options);
            dialog.SetOptions(options | PickFolders | ForceFileSystem);
            dialog.SetTitle("Code Universe で解析するフォルダーを選択");
            dialog.SetOkButtonLabel("フォルダーを接続");

            int result = dialog.Show(IntPtr.Zero);
            if (result == Cancelled) return null;
            Marshal.ThrowExceptionForHR(result);

            ShellItem folder;
            dialog.GetResult(out folder);
            try
            {
                IntPtr address;
                folder.GetDisplayName(FileSystemPath, out address);
                try { return Marshal.PtrToStringUni(address); }
                finally { Marshal.FreeCoTaskMem(address); }
            }
            finally { Marshal.ReleaseComObject(folder); }
        }
        finally { Marshal.ReleaseComObject(dialog); }
    }

    // Preserve the Windows SDK vtable order. Only the methods above are called.
    [ComImport, Guid("42F85136-DB7E-439C-85F1-E4075D135FC8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface FileDialog
    {
        [PreserveSig] int Show(IntPtr owner);
        void SetFileTypes(uint count, IntPtr types);
        void SetFileTypeIndex(uint index);
        void GetFileTypeIndex(out uint index);
        void Advise(IntPtr events, out uint cookie);
        void Unadvise(uint cookie);
        void SetOptions(uint options);
        void GetOptions(out uint options);
        void SetDefaultFolder(ShellItem folder);
        void SetFolder(ShellItem folder);
        void GetFolder(out ShellItem folder);
        void GetCurrentSelection(out ShellItem item);
        void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string name);
        void GetFileName(out IntPtr name);
        void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string title);
        void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string text);
        void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string text);
        void GetResult(out ShellItem item);
    }

    [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface ShellItem
    {
        void BindToHandler(IntPtr context, ref Guid handler, ref Guid interfaceId, out IntPtr result);
        void GetParent(out ShellItem parent);
        void GetDisplayName(uint kind, out IntPtr name);
    }
}
