use super::fields::Fields;
use crate::calendar::now_iso;
use crate::identifier::new_id;
use crate::json::{self, JsonValue};

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Client {
    pub id: String,
    pub name: String,
    pub company: String,
    pub email: String,
    pub address: String,
    pub notes: String,
    pub created_at: String,
    pub updated_at: String,
}

impl Client {
    pub fn new(name: String, now: &str) -> Self {
        Self {
            id: new_id(),
            name,
            company: String::new(),
            email: String::new(),
            address: String::new(),
            notes: String::new(),
            created_at: now.to_string(),
            updated_at: now.to_string(),
        }
    }

    pub fn decode(value: &JsonValue) -> Result<Self, String> {
        let fields = Fields::of(value, "client")?;
        Ok(Self {
            id: fields.text_required("id")?,
            name: fields.text("name")?.unwrap_or_default(),
            company: fields.text("company")?.unwrap_or_default(),
            email: fields.text("email")?.unwrap_or_default(),
            address: fields.text("address")?.unwrap_or_default(),
            notes: fields.text("notes")?.unwrap_or_default(),
            created_at: fields.text("createdAt")?.unwrap_or_else(now_iso),
            updated_at: fields.text("updatedAt")?.unwrap_or_else(now_iso),
        })
    }

    pub fn encode(&self) -> JsonValue {
        json::object([
            ("address", json::string(&self.address)),
            ("company", json::string(&self.company)),
            ("createdAt", json::string(&self.created_at)),
            ("email", json::string(&self.email)),
            ("id", json::string(&self.id)),
            ("name", json::string(&self.name)),
            ("notes", json::string(&self.notes)),
            ("updatedAt", json::string(&self.updated_at)),
        ])
    }
}
