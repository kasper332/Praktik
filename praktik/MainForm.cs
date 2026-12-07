public sealed class MainForm : Form
{
public MainForm(User? user)
    {
     Text = "Цветочный магазин — Главное меню";
      ClientSize = new Size(900, 600);
      MinimumSize = new Size(900, 600);
      Font = new Font("Georgia", 10);
  Icon = new Icon(Path.Combine(AppContext.BaseDirectory, "Data", "icon.ico"));

       var label = new Label
        {
     Text = user?.FullName ?? "Гость",
         AutoSize = true,
       Anchor = AnchorStyles.Top | AnchorStyles.Right,
        Location = new Point(Width - 200, 12)
        };
     label.Location = new Point(ClientSize.Width - label.PreferredWidth - 16, 12);
       Controls.Add(label);

     var menu = new FlowLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(24) };
    menu.Controls.Add(MakeButton("Каталог", (_, _) => new CatalogForm(user).ShowDialog(this)));
     if (user is { RoleName: "Менеджер" or "Администратор" })
        {
     menu.Controls.Add(MakeButton("Заказы", (_, _) => new OrdersForm(user).ShowDialog(this)));
        menu.Controls.Add(MakeButton("Отчёты", (_, _) => new ReportsForm().ShowDialog(this)));
        }
     if (user is { RoleName: "Администратор" })
        {
          menu.Controls.Add(MakeButton("Файлы", (_, _) => new FilesForm().ShowDialog(this)));
          menu.Controls.Add(MakeButton("Процессы", (_, _) => new ProcessesForm().ShowDialog(this)));
        menu.Controls.Add(MakeButton("Эмулятор датчика", (_, _) => new SensorForm().ShowDialog(this)));
        }
      Controls.Add(menu);

     var btnBack = new Button { Text = "Выход", Dock = DockStyle.Bottom };
       btnBack.Click += (_, _) => Close();
      Controls.Add(btnBack);
    }

private static Button MakeButton(string text, EventHandler click)
    {
      var b = new Button { Text = text, Width = 220, Height = 56, Margin = new Padding(8),
         BackColor = Color.FromArgb(0xB0, 0x30, 0x60), ForeColor = Color.White };
      b.Click += click;
        return b;
    }
}