namespace TinyMaui;

public class MainPage : ContentPage
{
	int count;

	public MainPage()
	{
		BackgroundColor = Color.FromArgb("#F8FAFC");

		var heading = new Label
		{
			Text = "TinyMaui on iOS",
			FontSize = 28,
			FontAttributes = FontAttributes.Bold,
			TextColor = Color.FromArgb("#0F172A"),
			HorizontalOptions = LayoutOptions.Center
		};

		var subtitle = new Label
		{
			Text = "Built with .NET MAUI without a local Mac.",
			FontSize = 15,
			TextColor = Color.FromArgb("#475569"),
			HorizontalOptions = LayoutOptions.Center
		};

		var button = new Button
		{
			Text = "Tap me",
			BackgroundColor = Color.FromArgb("#2563EB"),
			TextColor = Colors.White,
			CornerRadius = 10,
			Padding = new Thickness(24, 14),
			HorizontalOptions = LayoutOptions.Center
		};

		button.Clicked += (_, _) =>
		{
			count++;
			button.Text = count == 1 ? "Tapped 1 time" : $"Tapped {count} times";
		};

		Content = new VerticalStackLayout
		{
			Padding = 32,
			Spacing = 18,
			VerticalOptions = LayoutOptions.Center,
			Children =
			{
				heading,
				subtitle,
				button
			}
		};
	}
}
