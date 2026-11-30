using System;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using SoftDeck.Windows.Core;

namespace SoftDeck.Windows.App;

public partial class DeckEditor : Window
{
    private readonly WindowsDecks _decks;
    private readonly DesktopResources _resources;
    private readonly Func<Guid> _agent;
    private WindowsDeck? _selected;
    private int _slot;

    internal DeckEditor(WindowsDecks decks, DesktopResources resources, Func<Guid> agent)
    {
        _decks = decks;
        _resources = resources;
        _agent = agent;
        InitializeComponent();
        Title = UiText.Choose("SoftDeck Deck Editor", "Trình sửa Deck SoftDeck");
        CreateButton.Content = UiText.Choose("New Deck", "Deck mới");
        DeleteButton.Content = UiText.Choose("Delete Deck", "Xóa Deck");
        PublishButton.Content = UiText.Choose("Publish to phones", "Chia sẻ lên điện thoại");
        WithdrawButton.Content = UiText.Choose("Stop publishing", "Dừng chia sẻ");
        LayoutLabel.Text = UiText.Choose("Name, rows and columns", "Tên, số hàng và số cột");
        LayoutButton.Content = UiText.Choose("Save layout", "Lưu bố cục");
        SaveTileButton.Content = UiText.Choose("Save button", "Lưu nút");
        ClearTileButton.Content = UiText.Choose("Clear button", "Xóa nút");
        Reload(null);
    }

    private void Reload(Guid? id)
    {
        Decks.ItemsSource = _decks.Items;
        Decks.SelectedItem = _decks.Items.FirstOrDefault(item => item.Id == id) ?? _decks.Items.FirstOrDefault();
        RefreshPublication();
        RefreshLayout();
    }

    private void SelectDeck(object sender, SelectionChangedEventArgs args)
    {
        _selected = Decks.SelectedItem as WindowsDeck;
        _slot = 0;
        RefreshLayout();
    }

    private void RefreshLayout()
    {
        Editor.IsEnabled = _selected is not null;
        DeleteButton.IsEnabled = _selected is not null;
        PublishButton.IsEnabled = _selected is not null;
        Board.Children.Clear();
        DeckName.Text = _selected?.Name ?? "";
        RowCount.Text = _selected?.Rows.ToString() ?? "";
        ColumnCount.Text = _selected?.Columns.ToString() ?? "";
        if (_selected is not { } deck) return;
        Board.Rows = deck.Rows;
        Board.Columns = deck.Columns;
        for (var index = 0; index < deck.Rows * deck.Columns; index++)
        {
            var slot = index;
            var tile = deck.Tiles.FirstOrDefault(item => item.Slot == slot);
            var button = new System.Windows.Controls.Button
            {
                Content = tile?.Title ?? UiText.Choose("Empty", "Trống"),
                Margin = new Thickness(2), MinHeight = 38,
                FontWeight = slot == _slot ? FontWeights.SemiBold : FontWeights.Normal,
                ToolTip = slot + 1
            };
            button.Click += (_, _) => { _slot = slot; RefreshLayout(); };
            Board.Children.Add(button);
        }
        var selectedTile = deck.Tiles.FirstOrDefault(item => item.Slot == _slot);
        SlotLabel.Text = UiText.Choose($"Button {_slot + 1} · choose a shared resource",
            $"Nút {_slot + 1} · chọn tài nguyên đã chia sẻ");
        TileName.Text = selectedTile?.Title ?? "";
        Resource.ItemsSource = _resources.Items.Where(item => item.AllowRemote).OrderBy(item => item.Name).ToArray();
        Resource.SelectedItem = (Resource.ItemsSource as DesktopResource[])?
            .FirstOrDefault(item => item.Id == selectedTile?.Resource);
        RefreshModes(selectedTile?.Mode);
        ClearTileButton.IsEnabled = selectedTile is not null;
    }

    private void SelectResource(object sender, SelectionChangedEventArgs args)
    {
        if (Mode is null) return;
        RefreshModes(Mode.SelectedItem as string);
        if (string.IsNullOrWhiteSpace(TileName.Text) && Resource.SelectedItem is DesktopResource item)
            TileName.Text = item.Name;
    }

    private void RefreshModes(string? mode)
    {
        var website = (Resource.SelectedItem as DesktopResource)?.Kind == DesktopResourceKind.Website;
        Mode.ItemsSource = website ? new[] { "open" } : new[] { "open", "reveal" };
        Mode.SelectedItem = mode == "reveal" && !website ? "reveal" : "open";
        SaveTileButton.IsEnabled = Resource.SelectedItem is DesktopResource;
    }

    private void Create(object sender, RoutedEventArgs args) => Run(() =>
    {
        var deck = _decks.Create(UiText.Choose("New Deck", "Deck mới"));
        Reload(deck.Id);
    });

    private void SaveLayout(object sender, RoutedEventArgs args) => Run(() =>
    {
        if (_selected is not { } deck || !int.TryParse(RowCount.Text, out var rows) ||
            !int.TryParse(ColumnCount.Text, out var columns) || rows is < 1 or > 8 || columns is < 1 or > 8 ||
            deck.Tiles.Any(tile => tile.Slot / deck.Columns >= rows || tile.Slot % deck.Columns >= columns))
            throw new InvalidDataException("Choose 1–8 rows and columns, and clear buttons outside the new layout first.");
        var tiles = deck.Tiles.Select(tile => tile with { Slot = tile.Slot / deck.Columns * columns +
            tile.Slot % deck.Columns }).ToArray();
        Save(deck with { Name = DeckName.Text.Trim(), Rows = rows, Columns = columns, Tiles = tiles });
    });

    private void SaveTile(object sender, RoutedEventArgs args) => Run(() =>
    {
        if (_selected is not { } deck || Resource.SelectedItem is not DesktopResource resource ||
            Mode.SelectedItem is not string mode) return;
        var original = deck.Tiles.FirstOrDefault(tile => tile.Slot == _slot);
        var tile = new WindowsDeckTile(original?.Id ?? Guid.NewGuid(), original?.Binding ?? Guid.NewGuid(),
            _slot, TileName.Text.Trim(), resource.Id, mode);
        Save(deck with { Tiles = [.. deck.Tiles.Where(item => item.Slot != _slot), tile] });
    });

    private void ClearTile(object sender, RoutedEventArgs args) => Run(() =>
    {
        if (_selected is { } deck) Save(deck with { Tiles = deck.Tiles.Where(tile => tile.Slot != _slot).ToArray() });
    });

    private void Save(WindowsDeck deck)
    {
        var slot = _slot;
        Reload(_decks.Update(deck).Id);
        _slot = Math.Clamp(slot, 0, deck.Rows * deck.Columns - 1);
        RefreshLayout();
    }

    private void DeleteDeck(object sender, RoutedEventArgs args) => Run(() =>
    {
        if (_selected is not { } deck || System.Windows.MessageBox.Show(this,
            UiText.Choose($"Delete {deck.Name}?", $"Xóa {deck.Name}?"), Title,
            MessageBoxButton.YesNo, MessageBoxImage.Question, MessageBoxResult.No) != MessageBoxResult.Yes) return;
        _decks.Delete(deck.Id);
        Reload(null);
    });

    private void Publish(object sender, RoutedEventArgs args) => Run(() =>
    {
        if (_selected is { } deck)
            _decks.Publish(deck.Id, _agent(), id => _resources.Items.FirstOrDefault(resource => resource.Id == id),
                PortableIcon);
        RefreshPublication();
    });

    private void Withdraw(object sender, RoutedEventArgs args) => Run(() =>
    {
        _decks.Withdraw();
        RefreshPublication();
    });

    private void RefreshPublication()
    {
        WithdrawButton.IsEnabled = _decks.Published is not null;
        Publication.Text = _decks.Published is { } published ?
            UiText.Choose($"Published revision {published.Revision} · {published.Name}",
                $"Phiên bản chia sẻ {published.Revision} · {published.Name}") :
            UiText.Choose("No Deck published.", "Chưa chia sẻ Deck.");
    }

    private static byte[]? PortableIcon(DesktopResource resource)
    {
        if (ResourceLibrary.IconOf(resource) is not BitmapSource icon) return null;
        try
        {
            var opaque = new FormatConvertedBitmap(icon, PixelFormats.Bgr24, null, 0);
            var encoder = new JpegBitmapEncoder { QualityLevel = 48 };
            encoder.Frames.Add(BitmapFrame.Create(opaque));
            using var data = new MemoryStream();
            encoder.Save(data);
            return data.ToArray();
        }
        catch (Exception error) when (error is NotSupportedException or ArgumentException or IOException or
            System.Runtime.InteropServices.COMException)
        {
            return null;
        }
    }

    private void Run(Action action)
    {
        try { Result.Text = ""; action(); }
        catch (InvalidDataException error) { Result.Text = error.Message; }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or
            System.Security.Cryptography.CryptographicException or System.Text.Json.JsonException or
            System.Runtime.InteropServices.COMException or OverflowException)
        {
            Result.Text = UiText.Choose("Could not save the Deck.", "Không lưu được Deck.");
        }
    }
}
