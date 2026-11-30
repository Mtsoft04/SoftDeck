namespace SoftDeck.Windows.Core;

public static class ProductVersion
{
    public static string Value { get; } = typeof(ProductVersion).Assembly.GetName().Version!.ToString(3);
}
