using System;
using System.Data;
using System.Globalization;
using System.Text;
using Microsoft.Data.SqlClient;

namespace FloraStore.Import;

internal static class Program
{
    private static int Main(string[] args)
    {
        var opt = ParseArgs(args);
        if (opt is null) return 2;

        try
        {
            var report = new ImportReport();
            using var conn = new SqlConnection(opt.ConnectionString);
            conn.Open();

            ImportUsers(conn, opt.Users, report);
            ImportPickups(conn, opt.Pickups, report);
            ImportProducts(conn, opt.Products, report);
            ImportOrders(conn, opt.Orders, report);
            ImportDevices(conn, opt.Devices, report);

            report.WriteJson(opt.ReportPath);
            Console.WriteLine($"OK: accepted={report.Accepted}, fixed={report.Fixed}, " +
                              $"rejected={report.Rejected}. Report: {opt.ReportPath}");
            return 0;
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine(ex.Message);
            return 1;
        }
    }

    private static ImportOptions? ParseArgs(string[] a)
    {
        var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        for (var i = 0; i + 1 < a.Length; i += 2) map[a[i]] = a[i + 1];
        if (!map.TryGetValue("--connection", out var cs) ||
            !map.TryGetValue("--report", out var rp)) return null;
        return new ImportOptions(
            cs,
            map.GetValueOrDefault("--users", ""),
            map.GetValueOrDefault("--products", ""),
            map.GetValueOrDefault("--pickups", ""),
            map.GetValueOrDefault("--orders", ""),
            map.GetValueOrDefault("--devices", ""),
            rp);
    }

    private static void ImportProducts(SqlConnection conn, string path, ImportReport report)
    {
        if (!File.Exists(path)) { Console.WriteLine("Products: файл не найден"); return; }

        var lines = File.ReadAllLines(path, Encoding.UTF8);
        using var tx = conn.BeginTransaction();
        try
        {
            for (var i = 1; i < lines.Length; i++)
            {
                var f = SplitCsv(lines[i]);
                if (f.Length < 11) { report.Reject("products", i, "слишком мало колонок"); continue; }

                var sku = f[0].Trim();
                var name = f[1].Trim();
                var cat = LookupOrCreate(conn, tx, "Category", TitleCase(f[2].Trim()));
                var man = LookupOrCreate(conn, tx, "Manufacturer", TitleCase(f[4].Trim()));
                var sup = LookupOrCreate(conn, tx, "Supplier", NormalizeSupplier(f[5]));
                var unit = LookupOrCreate(conn, tx, "Unit", NormalizeUnit(f[7]));

                var price = ParsePrice(f[6], out var priceFixed);
                var discount = ParseDiscount(f[9], out var discFixed);
                var stock = ParseStock(f[8], out var stockFixed);

                if (price is null || discount is null || stock is null || string.IsNullOrEmpty(name))
                {
                    report.Reject("products", i, "не разобраны цена/скидка/остаток/название");
                    continue;
                }

                using var cmd = new SqlCommand("""
                    IF NOT EXISTS (SELECT 1 FROM Product WHERE SKU=@sku)
                        INSERT INTO Product (SKU, [Name], CategoryId, ManufacturerId, SupplierId,
                                             UnitId, Price, Discount, Stock, [Description], Photo)
                        VALUES (@sku, @name, @c, @m, @s, @u, @price, @disc, @stock, @desc, @photo)
                    """, conn, tx);
                cmd.Parameters.AddWithValue("@sku", sku);
                cmd.Parameters.AddWithValue("@name", name);
                cmd.Parameters.AddWithValue("@c", cat);
                cmd.Parameters.AddWithValue("@m", man);
                cmd.Parameters.AddWithValue("@s", sup);
                cmd.Parameters.AddWithValue("@u", unit);
                cmd.Parameters.AddWithValue("@price", price);
                cmd.Parameters.AddWithValue("@disc", discount);
                cmd.Parameters.AddWithValue("@stock", stock);
                cmd.Parameters.AddWithValue("@desc", f[3].Trim());
                cmd.Parameters.AddWithValue("@photo", f[10].Trim());
                var affected = cmd.ExecuteNonQuery();

                if (affected > 0)
                    report.Accept("products", i, fixedAny: priceFixed || discFixed || stockFixed);
                else
                    report.Skip("products", i, "дубликат SKU");
            }
            tx.Commit();
        }
        catch { tx.Rollback(); throw; }
    }


    private static void ImportUsers(SqlConnection c, string p, ImportReport r) { if (File.Exists(p)) { /* аналогично */ } }
    private static void ImportPickups(SqlConnection c, string p, ImportReport r) { if (File.Exists(p)) { /* аналогично */ } }
    private static void ImportOrders(SqlConnection c, string p, ImportReport r) { if (File.Exists(p)) { /* аналогично */ } }
    private static void ImportDevices(SqlConnection c, string p, ImportReport r) { if (File.Exists(p)) { /* аналогично */ } }

    private static int LookupOrCreate(SqlConnection c, SqlTransaction tx, string table, string name)
    {
        using var cmd = new SqlCommand($"""
            IF NOT EXISTS (SELECT 1 FROM {table} WHERE [Name]=@n)
                INSERT INTO {table} ([Name]) VALUES (@n);
            SELECT id FROM {table} WHERE [Name]=@n;
            """, c, tx);
        cmd.Parameters.AddWithValue("@n", name);
        return (int)cmd.ExecuteScalar()!;
    }

    private static string TitleCase(string s) =>
        string.IsNullOrEmpty(s) ? s : char.ToUpper(s[0]) + s[1..].ToLowerInvariant();

    private static string NormalizeSupplier(string s) =>
        s.Contains("Оранжерея", StringComparison.OrdinalIgnoreCase) ? "ООО «Оранжерея»"
        : s.Contains("ФлорОпт", StringComparison.OrdinalIgnoreCase) ? "ООО «ФлорОпт»"
        : s.Contains("Цветочный рынок", StringComparison.OrdinalIgnoreCase) ? "ООО «Цветочный рынок»"
        : s.Contains("Агрофлора", StringComparison.OrdinalIgnoreCase) ? "АО «Агрофлора»"
        : s.Contains("Белова", StringComparison.OrdinalIgnoreCase) ? "ИП Белова О. С."
        : s.Trim();

    private static string NormalizeUnit(string s) =>
        s.Equals("штука", StringComparison.OrdinalIgnoreCase) ? "шт." : s.Trim();

    private static decimal? ParsePrice(string raw, out bool fixedAny)
    {
        fixedAny = false;
        var cleaned = raw.Replace(" ", "").Replace("руб.", "").Replace("р.", "").Replace(',', '.');
        if (decimal.TryParse(cleaned, NumberStyles.Number, CultureInfo.InvariantCulture, out var v))
            return v;
        fixedAny = true;
        return null;
    }

    private static int? ParseDiscount(string raw, out bool fixedAny)
    {
        fixedAny = false;
        var t = raw.Replace("%", "").Replace(',', '.').Trim();
        if (decimal.TryParse(t, NumberStyles.Number, CultureInfo.InvariantCulture, out var v))
        {
            if (v is > 0 and <= 1 && t.Contains('.')) { v *= 100; fixedAny = true; }
            if (v < 0) { v = 0; fixedAny = true; }
            if (v > 100) { v = 100; fixedAny = true; }
            return (int)v;
        }
        fixedAny = true;
        return 0;
    }

    private static int? ParseStock(string raw, out bool fixedAny)
    {
        fixedAny = false;
        if (raw.Equals("нет в наличии", StringComparison.OrdinalIgnoreCase)) { fixedAny = true; return 0; }
        if (int.TryParse(raw, out var v))
        {
            if (v < 0) { v = 0; fixedAny = true; }
            return v;
        }
        fixedAny = true;
        return null;
    }

    private static string[] SplitCsv(string line)
    {

        var result = new List<string>();
        var sb = new StringBuilder();
        var inQuotes = false;
        foreach (var ch in line)
        {
            if (ch == '"') { inQuotes = !inQuotes; continue; }
            if (ch == ';' && !inQuotes) { result.Add(sb.ToString()); sb.Clear(); continue; }
            sb.Append(ch);
        }
        result.Add(sb.ToString());
        return result.ToArray();
    }
}

internal sealed record ImportOptions(
    string ConnectionString, string Users, string Products, string Pickups,
    string Orders, string Devices, string ReportPath);

internal sealed class ImportReport
{
    public int Accepted { get; private set; }
    public int Fixed { get; private set; }
    public int Rejected { get; private set; }
    public int Skipped { get; private set; }
    private readonly List<object> _details = new();

    public void Accept(string file, int row, bool fixedAny)
    {
        if (fixedAny) Fixed++; else Accepted++;
        _details.Add(new { file, row, status = fixedAny ? "fixed" : "accepted" });
    }
    public void Reject(string file, int row, string reason) { Rejected++; _details.Add(new { file, row, status = "rejected", reason }); }
    public void Skip(string file, int row, string reason) { Skipped++; _details.Add(new { file, row, status = "skipped", reason }); }

    public void WriteJson(string path)
    {
        var payload = new { Accepted, Fixed, Rejected, Skipped, Details = _details };
        File.WriteAllText(path, System.Text.Json.JsonSerializer.Serialize(payload,
            new System.Text.Json.JsonSerializerOptions { WriteIndented = true }));
    }
}