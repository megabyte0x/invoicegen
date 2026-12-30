use super::Context;
use crate::error::CliError;
use crate::json;
use crate::output::Facts;

pub fn show(context: &Context) -> Result<String, CliError> {
    let profile = context.store.load()?.business_profile;
    let text = format!(
        "Name: {}\nEmail: {}\nAddress: {}\nTax ID: {}\nCurrency: {}\nPayment Terms Days: {}\n",
        profile.name,
        profile.email,
        profile.address,
        profile.tax_identifier,
        profile.currency_code,
        profile.payment_terms_days,
    );
    Ok(Facts {
        names: ["field", "value"],
        values: [
            ("name", json::string(profile.name)),
            ("email", json::string(profile.email)),
            ("address", json::string(profile.address)),
            ("taxIdentifier", json::string(profile.tax_identifier)),
            ("currencyCode", json::string(profile.currency_code)),
            ("paymentTermsDays", json::integer(profile.payment_terms_days)),
        ],
        text: &text,
    }
    .render(context.format))
}

pub fn set(context: &Context) -> Result<String, CliError> {
    context.change_book(|book| {
        let profile = &mut book.business_profile;
        context.set_text("name", &mut profile.name);
        context.set_text("email", &mut profile.email);
        context.set_text("address", &mut profile.address);
        context.set_text("tax-id", &mut profile.tax_identifier);
        context.set_text("currency", &mut profile.currency_code);
        if let Some(days) = context.arguments.option("terms-days") {
            profile.payment_terms_days = days.parse().map_err(|_| {
                CliError::invalid_value(format!("invalid integer for --terms-days: {days}"))
            })?;
            // A number outside the limits becomes the nearest one inside, as it always has.
            profile.payment_terms_days = profile.payment_terms_days_clamped();
        }
        Ok("Updated profile\n".to_string())
    })
}
