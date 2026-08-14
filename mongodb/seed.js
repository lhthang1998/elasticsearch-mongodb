const bookstore = db.getSiblingDB("bookstore");

const books = [
    {
        _id: 1,
        id: 1,
        name: "Tôi thấy hoa vàng trên cỏ xanh",
        description: "Tiểu thuyết của Nguyễn Nhật Ánh về tuổi thơ miền quê",
        year: 2010
    },
    {
        _id: 2,
        id: 2,
        name: "Nhà giả kim",
        description: "Hành trình tìm kiếm kho báu và ý nghĩa cuộc đời của Santiago",
        year: 1988
    },
    {
        _id: 3,
        id: 3,
        name: "Đắc nhân tâm",
        description: "Cuốn sách kinh điển về nghệ thuật giao tiếp và ứng xử",
        year: 1936
    },
];

const authors = [
    {
        _id: 1,
        id: 1,
        name: "Nguyễn Nhật Ánh",
        biography: "Nhà văn Việt Nam nổi tiếng với các tác phẩm về tuổi thơ",
        country: "Việt Nam"
    },
    {
        _id: 2,
        id: 2,
        name: "Paulo Coelho",
        biography: "Nhà văn Brazil, tác giả của Nhà giả kim",
        country: "Brazil"
    },
    {
        _id: 3,
        id: 3,
        name: "Dale Carnegie",
        biography: "Tác giả người Mỹ chuyên về phát triển bản thân và nghệ thuật giao tiếp",
        country: "Hoa Kỳ"
    }
];

function seed(collection, documents) {
    const exists = bookstore.getCollectionNames().includes(collection);
    if (exists && bookstore[collection].countDocuments() > 0) {
        print(`Collection bookstore.${collection} already has data - skipping seed`);
        return;
    }
    bookstore[collection].insertMany(documents);
    print(`Seeded ${documents.length} documents into bookstore.${collection}`);
}

seed("book", books)
seed("author", authors)