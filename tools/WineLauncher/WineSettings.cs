namespace GameServerContainers.Launchers;

internal static class WineSettings
{
    public static IReadOnlyList<string> PrepareArguments(WineLaunchConfiguration configuration, string[] commandArguments)
    {
        if (configuration.PreparedSettingsPath is { } preparedPath)
        {
            if (commandArguments.Length != 0)
            {
                throw new ArgumentException("準備済み設定を使う場合はゲームの起動引数を上書きできません");
            }

            return PrepareWithRequiredSettings(configuration, preparedPath);
        }

        if (commandArguments.Length != 0)
        {
            return commandArguments;
        }

        if (configuration.IniArgument is not { } ini)
        {
            return configuration.Arguments!;
        }

        var value = File.Exists(ini.Path) ? ReadValue(ini) : null;
        return configuration.Arguments!.Select(argument =>
            argument.Replace(ini.Placeholder, value ?? ini.DefaultValue, StringComparison.Ordinal)).ToArray();
    }

    private static IReadOnlyList<string> PrepareWithRequiredSettings(WineLaunchConfiguration configuration, string path)
    {
        if (configuration.MountedSettingsPath is { } mountedPath && !string.Equals(path, mountedPath, StringComparison.Ordinal))
        {
            throw new InvalidOperationException("準備済み設定のパスがゲームの設定と一致しません");
        }

        using var source = File.OpenRead(path);
        if (source.Length == 0)
        {
            throw new InvalidOperationException("準備済み設定が空です");
        }

        if (configuration.IniArgument is not { } ini)
        {
            return configuration.Arguments!;
        }

        using var reader = new StreamReader(source);
        var contents = reader.ReadToEnd();
        using var lines = new StringReader(contents);
        var section = "[" + ini.Section + "]";
        var prefix = ini.Key + "=";
        if (!string.Equals(lines.ReadLine(), section, StringComparison.Ordinal)
            || lines.ReadLine() is not { } nameLine || !nameLine.StartsWith(prefix, StringComparison.Ordinal))
        {
            throw new InvalidOperationException("準備済み設定が不正です");
        }

        var name = nameLine[prefix.Length..];
        if (name.Length is < 1 or > 64 || !char.IsAsciiLetterOrDigit(name[0])
            || !name.All(static character => char.IsAsciiLetterOrDigit(character) || character is ' ' or '_' or '-'))
        {
            throw new InvalidOperationException("サーバー名が不正です");
        }

        WritePrivateFile(ini.Path, contents);
        return configuration.Arguments!.Select(argument =>
            argument.Replace(ini.Placeholder, name, StringComparison.Ordinal)).ToArray();
    }

    private static void WritePrivateFile(string path, string contents)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        var temporary = path + "." + Guid.NewGuid().ToString("N");
        try
        {
            using (var writer = new StreamWriter(temporary, new FileStreamOptions
            {
                Mode = FileMode.CreateNew,
                Access = FileAccess.Write,
                UnixCreateMode = UnixFileMode.UserRead | UnixFileMode.UserWrite,
            }))
            {
                writer.Write(contents);
            }

            File.Move(temporary, path, overwrite: true);
        }
        finally
        {
            File.Delete(temporary);
        }
    }

    private static string? ReadValue(IniArgument ini)
    {
        var inSection = false;
        var section = "[" + ini.Section + "]";
        foreach (var line in File.ReadLines(ini.Path))
        {
            var text = line.Trim();
            if (text.StartsWith('['))
            {
                inSection = text.Equals(section, StringComparison.OrdinalIgnoreCase);
                continue;
            }

            var separator = text.IndexOf('=');
            if (inSection && separator > 0 &&
                text[..separator].Trim().Equals(ini.Key, StringComparison.OrdinalIgnoreCase))
            {
                var value = text[(separator + 1)..].Trim();
                return value.Length == 0 ? null : value;
            }
        }

        return null;
    }
}
