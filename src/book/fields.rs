//! Reads the fields of one JSON object from a store.
//!
//! A field that is missing or null gets a default, because earlier versions did not have every
//! field. A field of the wrong type is an error. Taking the default there would turn an amount
//! that someone mistyped into zero, and the next save would make that permanent.

use crate::json::{JsonObject, JsonValue};

pub struct Fields<'a> {
    object: &'a JsonObject,
    /// What the object is, for the error.
    owner: &'static str,
}

impl<'a> Fields<'a> {
    pub fn of(value: &'a JsonValue, owner: &'static str) -> Result<Self, String> {
        assert!(!owner.is_empty());
        match value {
            JsonValue::Object(object) => Ok(Self { object, owner }),
            _ => Err(format!("{owner} must be a JSON object")),
        }
    }

    pub fn text(&self, key: &str) -> Result<Option<String>, String> {
        match self.value(key) {
            None => Ok(None),
            Some(JsonValue::String(text)) => Ok(Some(text.clone())),
            Some(_) => Err(self.wrong_type(key, "text")),
        }
    }

    pub fn text_required(&self, key: &str) -> Result<String, String> {
        self.text(key)?
            .ok_or_else(|| format!("missing required string field: {key} (in {})", self.owner))
    }

    /// A reference to another object. Empty text refers to nothing.
    pub fn reference(&self, key: &str) -> Result<Option<String>, String> {
        Ok(self.text(key)?.filter(|id| !id.is_empty()))
    }

    pub fn integer(&self, key: &str) -> Result<Option<i64>, String> {
        match self.value(key) {
            None => Ok(None),
            Some(value) => {
                value.as_i64().map(Some).ok_or_else(|| self.wrong_type(key, "a whole number"))
            }
        }
    }

    pub fn float(&self, key: &str) -> Result<Option<f64>, String> {
        match self.value(key) {
            None => Ok(None),
            Some(value) => value.as_f64().map(Some).ok_or_else(|| self.wrong_type(key, "a number")),
        }
    }

    pub fn flag(&self, key: &str) -> Result<Option<bool>, String> {
        match self.value(key) {
            None => Ok(None),
            Some(JsonValue::Bool(flag)) => Ok(Some(*flag)),
            Some(_) => Err(self.wrong_type(key, "true or false")),
        }
    }

    pub fn list<T>(
        &self,
        key: &str,
        decode: impl Fn(&JsonValue) -> Result<T, String>,
    ) -> Result<Vec<T>, String> {
        match self.value(key) {
            None => Ok(Vec::new()),
            Some(JsonValue::Array(values)) => values.iter().map(decode).collect(),
            Some(_) => Err(self.wrong_type(key, "a list")),
        }
    }

    pub fn value(&self, key: &str) -> Option<&'a JsonValue> {
        assert!(!key.is_empty());
        self.object.get(key).filter(|value| **value != JsonValue::Null)
    }

    fn wrong_type(&self, key: &str, expected: &str) -> String {
        format!("{key} in {} must be {expected}", self.owner)
    }
}
