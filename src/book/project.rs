use super::fields::Fields;
use super::with_references;
use crate::calendar::now_iso;
use crate::identifier::new_id;
use crate::json::{self, JsonValue};

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Project {
    pub id: String,
    pub client_id: Option<String>,
    pub name: String,
    pub summary: String,
    pub hourly_rate_minor_units: i64,
    pub currency_code: String,
    pub created_at: String,
    pub updated_at: String,
}

impl Project {
    pub fn new(name: String, currency_code: String, now: &str) -> Self {
        Self {
            id: new_id(),
            client_id: None,
            name,
            summary: String::new(),
            hourly_rate_minor_units: 0,
            currency_code,
            created_at: now.to_string(),
            updated_at: now.to_string(),
        }
    }

    pub fn decode(value: &JsonValue) -> Result<Self, String> {
        let fields = Fields::of(value, "project")?;
        Ok(Self {
            id: fields.text_required("id")?,
            client_id: fields.reference("clientId")?,
            name: fields.text("name")?.unwrap_or_default(),
            summary: fields.text("summary")?.unwrap_or_default(),
            hourly_rate_minor_units: fields.integer("hourlyRateMinorUnits")?.unwrap_or(0),
            currency_code: fields.text("currencyCode")?.unwrap_or_else(|| "USD".to_string()),
            created_at: fields.text("createdAt")?.unwrap_or_else(now_iso),
            updated_at: fields.text("updatedAt")?.unwrap_or_else(now_iso),
        })
    }

    pub fn encode(&self) -> JsonValue {
        let project = json::object([
            ("createdAt", json::string(&self.created_at)),
            ("currencyCode", json::string(&self.currency_code)),
            ("hourlyRateMinorUnits", json::integer(self.hourly_rate_minor_units)),
            ("id", json::string(&self.id)),
            ("name", json::string(&self.name)),
            ("summary", json::string(&self.summary)),
            ("updatedAt", json::string(&self.updated_at)),
        ]);
        with_references(project, &[("clientId", &self.client_id)])
    }
}
