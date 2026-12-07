using FloraStore.Data;
using FloraStore.Core.Models;
using Microsoft.Data.SqlClient;

namespace FloraStore.Core.Services;

public sealed class OrderService : RepositoryBase
{
    private readonly UndoRedoService _undo;
    private readonly AuditService _audit;

    public OrderService(Database db, UndoRedoService undo, AuditService audit) : base(db)
    { _undo = undo; _audit = audit; }

    public IReadOnlyList<Order> List(int? statusId = null, DateTime? from = null, DateTime? to = null)
    {
        const string sql = """
            SELECT o.id, o.OrderDate, o.DeliveryDate, o.PickupPointId, o.UserId,
                   o.Code, o.StatusId, s.[Name], u.FullName
            FROM Orders o
            JOIN OrderStatus s ON s.id = o.StatusId
            LEFT JOIN Users u ON u.id = o.UserId
            WHERE (@st IS NULL OR o.StatusId = @st)
              AND (@from IS NULL OR o.OrderDate >= @from)
              AND (@to IS NULL OR o.OrderDate <= @to)
            ORDER BY o.OrderDate DESC, o.id DESC
            """;
        return Query(sql,
            r => new Order(
                r.GetInt32(0), r.GetDateTime(1),
                r.IsDBNull(2) ? null : r.GetDateTime(2),
                r.IsDBNull(3) ? null : r.GetInt32(3),
                r.IsDBNull(4) ? null : r.GetInt32(4),
                r.GetInt32(5), r.GetInt32(6), r.GetString(7),
                r.IsDBNull(8) ? null : r.GetString(8)),
            cmd =>
            {
                AddParam(cmd, "@st", statusId);
                AddParam(cmd, "@from", from);
                AddParam(cmd, "@to", to);
            });
    }

    public OrderDetails? Get(int id)
    {
        var header = QuerySingle(
            """
            SELECT o.id, o.OrderDate, o.DeliveryDate, o.PickupPointId, o.UserId,
                   o.Code, o.StatusId, s.[Name], u.FullName
            FROM Orders o
            JOIN OrderStatus s ON s.id = o.StatusId
            LEFT JOIN Users u ON u.id = o.UserId
            WHERE o.id = @id
            """,
            r => new Order(r.GetInt32(0), r.GetDateTime(1),
                r.IsDBNull(2) ? null : r.GetDateTime(2),
                r.IsDBNull(3) ? null : r.GetInt32(3),
                r.IsDBNull(4) ? null : r.GetInt32(4),
                r.GetInt32(5), r.GetInt32(6), r.GetString(7),
                r.IsDBNull(8) ? null : r.GetString(8)),
            cmd => AddParam(cmd, "@id", id));
        if (header is null) return null;

        var lines = Query(
            """
            SELECT oi.ProductId, p.SKU, p.[Name], oi.Quantity, p.Price, p.Discount
            FROM OrderItem oi JOIN Product p ON p.id = oi.ProductId
            WHERE oi.OrderId = @id
            """,
            r => new OrderLine(r.GetInt32(0), r.GetString(1), r.GetString(2),
                r.GetInt32(3), r.GetDecimal(4), r.GetInt32(5)),
            cmd => AddParam(cmd, "@id", id));

        return new OrderDetails(header, lines);
    }

    public int Create(int adminUserId, DateTime orderDate, DateTime? deliveryDate,
                      int? pickupPointId, int? clientId, int statusId,
                      IReadOnlyList<(int ProductId, int Qty)> lines, int? code = null)
    {
        if (deliveryDate is { } dd && dd < orderDate)
            throw new ArgumentException("Дата доставки не может быть раньше даты заказа.");
        foreach (var (_, qty) in lines)
            if (qty <= 0) throw new ArgumentException("Количество должно быть положительным.");

        using var conn = Db.Open();
        using var tx = conn.BeginTransaction();
        try
        {
            int newCode = code ?? Random.Shared.Next(100, 999);
            int id;
            using (var cmd = new SqlCommand("""
                INSERT INTO Orders (OrderDate, DeliveryDate, PickupPointId, UserId, Code, StatusId)
                OUTPUT INSERTED.id
                VALUES (@d, @dd, @pp, @u, @c, @st)
                """, conn, tx))
            {
                AddParam(cmd, "@d", orderDate);
                AddParam(cmd, "@dd", deliveryDate);
                AddParam(cmd, "@pp", pickupPointId);
                AddParam(cmd, "@u", clientId);
                AddParam(cmd, "@c", newCode);
                AddParam(cmd, "@st", statusId);
                id = (int)cmd.ExecuteScalar()!;
            }

            ApplyLines(conn, tx, id, lines, reserve: true);
            tx.Commit();

            _audit.Write(adminUserId, "Create", "Order", id.ToString(), null);
            _undo.Register(new UndoAction($"Создание заказа #{id}",
                Undo: () => DeleteInternal(adminUserId, id, txHandler: null),
                Redo: () => { /* пересоздать; в реальном проекте — с сохранением снапшота */ }));
            return id;
        }
        catch { tx.Rollback(); throw; }
    }

    public void Update(int adminUserId, int orderId, DateTime orderDate, DateTime? deliveryDate,
                       int? pickupPointId, int? clientId, int statusId,
                       IReadOnlyList<(int ProductId, int Qty)> newLines, bool confirmFinalStatusChange = false)
    {
        if (deliveryDate is { } dd && dd < orderDate)
            throw new ArgumentException("Дата доставки не может быть раньше даты заказа.");

        var details = Get(orderId) ?? throw new InvalidOperationException("Заказ не найден.");
        var isFinal = IsFinalStatus(details.Header.StatusName);
        if (isFinal && !confirmFinalStatusChange)
            throw new InvalidOperationException("Заказ в конечном статусе. Подтвердите изменение.");

        using var conn = Db.Open();
        using var tx = conn.BeginTransaction();
        try
        {
            using (var cmd = new SqlCommand("""
                UPDATE Orders
                   SET OrderDate=@d, DeliveryDate=@dd, PickupPointId=@pp,
                       UserId=@u, StatusId=@st
                 WHERE id=@id
                """, conn, tx))
            {
                AddParam(cmd, "@d", orderDate);
                AddParam(cmd, "@dd", deliveryDate);
                AddParam(cmd, "@pp", pickupPointId);
                AddParam(cmd, "@u", clientId);
                AddParam(cmd, "@st", statusId);
                AddParam(cmd, "@id", orderId);
                cmd.ExecuteNonQuery();
            }

   
            ApplyLines(conn, tx, orderId,
                details.Lines.Select(l => (l.ProductId, l.Quantity)).ToList(), reserve: false);
            using (var del = new SqlCommand("DELETE FROM OrderItem WHERE OrderId=@id", conn, tx))
            {
                AddParam(del, "@id", orderId);
                del.ExecuteNonQuery();
            }
            ApplyLines(conn, tx, orderId, newLines, reserve: true);

            tx.Commit();
            _audit.Write(adminUserId, "Update", "Order", orderId.ToString(), null);
        }
        catch { tx.Rollback(); throw; }
    }

    private static bool IsFinalStatus(string s) =>
        s is "Выдан" or "Отменён" or "Отменен";

    private void ApplyLines(SqlConnection conn, SqlTransaction tx, int orderId,
                            IReadOnlyList<(int ProductId, int Qty)> lines, bool reserve)
    {
        foreach (var (pid, qty) in lines)
        {
       
            if (reserve)
            {
                using var check = new SqlCommand(
                    "SELECT Stock FROM Product WITH (UPDLOCK) WHERE id=@id", conn, tx);
                AddParam(check, "@id", pid);
                var stock = (int)check.ExecuteScalar()!;
                if (stock < qty)
                    throw new InvalidOperationException($"Недостаточно товара (ProductId={pid}): остаток {stock}, требуется {qty}.");
            }

            using var change = new SqlCommand(
                reserve
                    ? "UPDATE Product SET Stock = Stock - @q WHERE id=@id"
                    : "UPDATE Product SET Stock = Stock + @q WHERE id=@id",
                conn, tx);
            AddParam(change, "@q", qty);
            AddParam(change, "@id", pid);
            change.ExecuteNonQuery();

            if (reserve)
            {
                using var ins = new SqlCommand(
                    "INSERT INTO OrderItem (OrderId, ProductId, Quantity) VALUES (@o, @p, @q)",
                    conn, tx);
                AddParam(ins, "@o", orderId);
                AddParam(ins, "@p", pid);
                AddParam(ins, "@q", qty);
                ins.ExecuteNonQuery();
            }
        }
    }

    private void DeleteInternal(int adminUserId, int orderId, SqlTransaction? txHandler)
    {
        using var conn = Db.Open();
        using var tx = conn.BeginTransaction();
        try
        {
            var lines = Query(
                "SELECT ProductId, Quantity FROM OrderItem WHERE OrderId=@id",
                r => (r.GetInt32(0), r.GetInt32(1)),
                cmd => AddParam(cmd, "@id", orderId));
            ApplyLines(conn, tx, orderId, lines, reserve: false);
            using var del = new SqlCommand("DELETE FROM Orders WHERE id=@id", conn, tx);
            AddParam(del, "@id", orderId);
            del.ExecuteNonQuery();
            tx.Commit();
        }
        catch { tx.Rollback(); throw; }
    }
}