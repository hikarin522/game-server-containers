using System.Globalization;
using UnitGenerator;

namespace GameServerContainers.Images;

[UnitOf(typeof(string), UnitGenerateOptions.Validate)]
internal readonly partial struct SteamAppId
{
    private partial void Validate()
    {
        if (string.IsNullOrEmpty(value) || !value.All(char.IsAsciiDigit))
        {
            throw new InvalidDataException("Steam app / branch が不正");
        }
    }
}

[UnitOf(typeof(string), UnitGenerateOptions.Validate)]
internal readonly partial struct SteamBuildId
{
    private partial void Validate()
    {
        // 応答に含まれる桁表記を JSON と比較用の版文字列で保つ。
        if (!value.All(char.IsAsciiDigit) || !long.TryParse(value, NumberStyles.None, CultureInfo.InvariantCulture, out var number) || number <= 0)
        {
            throw new InvalidDataException("Steam public buildId を確認できない");
        }
    }
}

[UnitOf(typeof(long), UnitGenerateOptions.Validate)]
internal readonly partial struct PaperBuildId
{
    private partial void Validate()
    {
        if (value <= 0)
        {
            throw new InvalidDataException("Paper build 番号が不正か重複している");
        }
    }
}

[UnitOf(typeof(string))]
internal readonly partial struct SourceVersion;
